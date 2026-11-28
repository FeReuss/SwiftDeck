import CoreGraphics
import Foundation

/// A controller input by meaning, the same on every brand (docs/tv-mode/PLAN.md §3). The face buttons follow
/// each brand's printed labels for Confirm and Cancel; Back is always the top button (Y, △, Nintendo X) and
/// Context the remaining one (X, □, Nintendo Y).
public enum DesktopButton: String, CaseIterable, Hashable, Sendable {
    case confirm, cancel, back, context
    case lb, rb, lt, rt, ls, rs
    case view, menu, home
    /// The DualSense / DualShock touchpad click.
    case touchpad
    case up, down, left, right

    var direction: MoveDirection? {
        switch self {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        default: return nil
        }
    }
}

/// One reading of the controller, without the GameController types. Sticks run -1...1 with y up; touches are
/// the touchpad's fingers, -1...1 on each axis.
public struct DesktopPad: Equatable, Sendable {
    public var buttons: Set<DesktopButton>
    public var leftStick: CGVector
    public var rightStick: CGVector
    public var touches: [CGPoint]

    public init(buttons: Set<DesktopButton> = [], leftStick: CGVector = .zero, rightStick: CGVector = .zero,
                touches: [CGPoint] = []) {
        self.buttons = buttons
        self.leftStick = leftStick
        self.rightStick = rightStick
        self.touches = touches
    }
}

/// What a reading means, edge by edge.
public enum DesktopInputEvent: Equatable, Sendable {
    case press(DesktopButton)
    /// `held` is true when a hold-aware button was released after its hold fired.
    case release(DesktopButton, held: Bool)
    /// A hold-aware button released before its hold.
    case tap(DesktopButton)
    /// A hold-aware button kept down past its threshold (once per press).
    case hold(DesktopButton)
    /// A step from the D-pad or the left stick, repeated while kept, as a list moves.
    case step(MoveDirection, fromStick: Bool)
    /// View and Menu held together: the quick menu where Home does not reach SwiftDeck (macOS may keep it).
    case chord
}

/// Turns readings into events: edges, taps and holds, and directional steps with key-repeat timing. Pure: the
/// driver feeds it a reading and the time, at its own rate.
public struct DesktopInputMachine {
    /// Buttons whose tap and hold mean different things (Back: back / close; View: keyboard / search;
    /// Home: quick menu / home).
    public static let holdAware: Set<DesktopButton> = [.back, .view, .home]
    /// Closing an app is never an accident: Back must be held 3 seconds. The others answer after 0.6.
    public static func holdThreshold(for button: DesktopButton) -> TimeInterval {
        button == .back ? 3 : 0.6
    }
    /// A release after this is no tap: letting go of Back half way through a hold cancels the close and does not
    /// go back either.
    public static let tapLimit: TimeInterval = 0.5
    public static let repeatDelay: TimeInterval = 0.38
    public static let repeatInterval: TimeInterval = 0.085
    /// The left stick steps once past this magnitude and releases below `stickRelease`.
    public static let stickEngage: CGFloat = 0.55
    public static let stickRelease: CGFloat = 0.35

    private var previous = DesktopPad()
    private var pressedAt: [DesktopButton: TimeInterval] = [:]
    private var holdFired: Set<DesktopButton> = []
    private var dpadNext: (direction: MoveDirection, at: TimeInterval)?
    private var stickNext: (direction: MoveDirection, at: TimeInterval)?
    private var chordFired = false
    /// View and Menu down together this long make the chord; before View's own hold, which it then replaces.
    public static let chordThreshold: TimeInterval = 0.5

    public init() {}

    /// How far a button has gone towards its hold, 0...1, while it is down and has not fired; nil otherwise.
    public func holdProgress(of button: DesktopButton, at now: TimeInterval) -> Double? {
        guard let start = pressedAt[button], !holdFired.contains(button) else { return nil }
        return min(1, max(0, (now - start) / Self.holdThreshold(for: button)))
    }

    /// The events since the last reading. `stickSteps` makes the left stick step like the D-pad (focus, the
    /// keyboard, lists); off, the stick is analog and steps nothing.
    public mutating func step(_ pad: DesktopPad, at now: TimeInterval, stickSteps: Bool) -> [DesktopInputEvent] {
        var events: [DesktopInputEvent] = []
        let pressed = pad.buttons.subtracting(previous.buttons)
        let released = previous.buttons.subtracting(pad.buttons)

        for button in DesktopButton.allCases where pressed.contains(button) {
            pressedAt[button] = now
            holdFired.remove(button)
            if button.direction == nil { events.append(.press(button)) }
        }
        if let view = pressedAt[.view], let menu = pressedAt[.menu], pad.buttons.isSuperset(of: [.view, .menu]) {
            if !chordFired, now - max(view, menu) >= Self.chordThreshold {
                chordFired = true
                // The chord replaces both buttons' own tap and hold.
                holdFired.formUnion([.view, .menu])
                events.append(.chord)
            }
        } else {
            chordFired = false
        }
        for button in DesktopButton.allCases where Self.holdAware.contains(button) && pad.buttons.contains(button) {
            if let start = pressedAt[button], !holdFired.contains(button),
               now - start >= Self.holdThreshold(for: button) {
                holdFired.insert(button)
                events.append(.hold(button))
            }
        }
        for button in DesktopButton.allCases where released.contains(button) {
            let held = holdFired.contains(button)
            let quick = pressedAt[button].map { now - $0 < Self.tapLimit } ?? false
            pressedAt[button] = nil
            holdFired.remove(button)
            guard button.direction == nil else { continue }
            if Self.holdAware.contains(button) && !held && quick { events.append(.tap(button)) }
            events.append(.release(button, held: held))
        }

        events += dpadSteps(pad, at: now)
        events += stickSteps ? leftStickSteps(pad.leftStick, at: now) : []
        if !stickSteps { stickNext = nil }
        previous = pad
        return events
    }

    /// Forgets everything held: a layer change must not replay a hold or a repeat into the next layer.
    public mutating func reset(keeping pad: DesktopPad) {
        previous = pad
        pressedAt = [:]
        holdFired = Set(pad.buttons)
        dpadNext = nil
        stickNext = nil
    }

    private mutating func dpadSteps(_ pad: DesktopPad, at now: TimeInterval) -> [DesktopInputEvent] {
        // The most recently pressed direction wins while several are down.
        let held = [DesktopButton.up, .down, .left, .right].filter { pad.buttons.contains($0) }
        guard let button = held.max(by: { (pressedAt[$0] ?? 0) < (pressedAt[$1] ?? 0) }),
              let direction = button.direction else {
            dpadNext = nil
            return []
        }
        if let next = dpadNext, next.direction == direction {
            guard now >= next.at else { return [] }
            dpadNext = (direction, now + Self.repeatInterval)
            return [.step(direction, fromStick: false)]
        }
        dpadNext = (direction, now + Self.repeatDelay)
        return [.step(direction, fromStick: false)]
    }

    private mutating func leftStickSteps(_ stick: CGVector, at now: TimeInterval) -> [DesktopInputEvent] {
        let magnitude = hypot(stick.dx, stick.dy)
        let threshold = stickNext == nil ? Self.stickEngage : Self.stickRelease
        guard magnitude >= threshold else {
            stickNext = nil
            return []
        }
        let direction: MoveDirection = abs(stick.dx) > abs(stick.dy)
            ? (stick.dx > 0 ? .right : .left)
            : (stick.dy > 0 ? .up : .down)
        if let next = stickNext, next.direction == direction {
            guard now >= next.at else { return [] }
            stickNext = (direction, now + Self.repeatInterval * 1.6)
            return [.step(direction, fromStick: true)]
        }
        stickNext = (direction, now + Self.repeatDelay)
        return [.step(direction, fromStick: true)]
    }
}

extension DesktopButton {
    /// The prompt drawn for this button. Prompts name buttons by label (`PromptButton.x` is the button printed
    /// X); TV mode's Back is the top button, printed X on a Nintendo pad and Y elsewhere, and Context the left one.
    public func prompt(nintendo: Bool) -> PromptButton? {
        switch self {
        case .confirm: return .a
        case .cancel: return .b
        case .back: return nintendo ? .x : .y
        case .context: return nintendo ? .y : .x
        case .lb: return .lb
        case .rb: return .rb
        case .lt: return .lt
        case .rt: return .rt
        case .rs: return .rs
        case .view: return .view
        case .menu: return .menu
        case .ls, .home, .touchpad, .up, .down, .left, .right: return nil
        }
    }

    /// Whether prompts are drawn with Nintendo's letters: chosen in Settings, or Automatic with one connected.
    public static func nintendoPrompts(style: ButtonNameStyle, connected: ConnectedPad) -> Bool {
        style == .nintendo || (style == .automatic && connected == .nintendo)
    }
}
