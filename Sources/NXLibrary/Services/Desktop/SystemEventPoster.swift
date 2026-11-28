import AppKit
import CoreGraphics
import NXLibraryCore

/// Mouse, scroll and keyboard events for the app in front, posted as if from the hardware (Quartz coordinates:
/// origin at the top left of the main screen, y down). Needs the Accessibility permission; without it macOS
/// drops them silently.
@MainActor
final class SystemEventPoster {
    /// Written into every event SwiftDeck posts, so a real mouse can be told apart from the controller's pointer.
    nonisolated static let marker: Int64 = 0x5357_444B
    private let source: CGEventSource? = {
        let source = CGEventSource(stateID: .hidSystemState)
        source?.userData = SystemEventPoster.marker
        return source
    }()
    private var buttonsDown: Set<MouseButtonKey> = []
    private var lastClick: (button: MouseButtonKey, at: TimeInterval, location: CGPoint, count: Int)?
    /// LT held: arrows and clicks carry Shift.
    var shiftHeld = false

    private enum MouseButtonKey: Hashable { case left, right, middle }

    /// Where the pointer is now.
    var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    /// The union of every screen, in Quartz coordinates: the pointer stays inside.
    private var desktopBounds: CGRect {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        return NSScreen.screens.reduce(CGRect.null) { union, screen in
            union.union(DesktopLayout.axRect(fromAppKit: screen.frame, mainHeight: mainHeight))
        }
    }

    /// Moves the pointer, dragging when a button is down so selections and drags follow it.
    func movePointer(by delta: CGVector) {
        guard delta != .zero else { return }
        let bounds = desktopBounds
        var target = location
        target.x = min(max(target.x + delta.dx, bounds.minX), bounds.maxX - 1)
        target.y = min(max(target.y + delta.dy, bounds.minY), bounds.maxY - 1)
        let type: CGEventType
        let button: CGMouseButton
        if buttonsDown.contains(.left) { (type, button) = (.leftMouseDragged, .left) }
        else if buttonsDown.contains(.right) { (type, button) = (.rightMouseDragged, .right) }
        else { (type, button) = (.mouseMoved, .left) }
        post(CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button))
    }

    /// Puts the pointer somewhere without a drag (the centre of an app that just opened).
    func warp(to point: CGPoint) {
        post(CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left))
    }

    /// A button goes down or up where the pointer is. Quick presses at the same spot count as a double click.
    func mouse(_ button: MouseButton, down: Bool) {
        let key: MouseButtonKey = button == .left ? .left : button == .right ? .right : .middle
        let point = location
        let (type, cgButton): (CGEventType, CGMouseButton)
        switch (key, down) {
        case (.left, true): (type, cgButton) = (.leftMouseDown, .left)
        case (.left, false): (type, cgButton) = (.leftMouseUp, .left)
        case (.right, true): (type, cgButton) = (.rightMouseDown, .right)
        case (.right, false): (type, cgButton) = (.rightMouseUp, .right)
        case (.middle, true): (type, cgButton) = (.otherMouseDown, .center)
        case (.middle, false): (type, cgButton) = (.otherMouseUp, .center)
        }
        if down {
            guard buttonsDown.insert(key).inserted else { return }
            let now = ProcessInfo.processInfo.systemUptime
            var count = 1
            if let last = lastClick, last.button == key, now - last.at < NSEvent.doubleClickInterval,
               hypot(last.location.x - point.x, last.location.y - point.y) < 6 {
                count = last.count + 1
            }
            lastClick = (key, now, point, count)
        } else {
            guard buttonsDown.remove(key) != nil else { return }
        }
        let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: cgButton)
        event?.setIntegerValueField(.mouseEventClickState, value: Int64(lastClick?.count ?? 1))
        if shiftHeld { event?.flags.insert(.maskShift) }
        post(event)
    }

    /// Lets go of every button (a layer opened over a drag, or the session ended).
    func releaseButtons() {
        for key in buttonsDown {
            mouse(key == .left ? .left : key == .right ? .right : .middle, down: false)
        }
    }

    /// Clicks at a point: the focus engine's fallback when an element has no press action.
    func click(at point: CGPoint, button: MouseButton = .left) {
        warp(to: point)
        mouse(button, down: true)
        mouse(button, down: false)
    }

    /// Pixel scroll under the pointer, both axes.
    func scroll(by delta: CGVector) {
        let dy = Int32(delta.dy.rounded())
        let dx = Int32(delta.dx.rounded())
        guard dx != 0 || dy != 0 else { return }
        post(CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: dy, wheel2: dx, wheel3: 0))
    }

    func key(_ chord: KeyChord) {
        guard let code = Self.keyCode(chord.key) else { return }
        var flags: CGEventFlags = []
        if chord.command { flags.insert(.maskCommand) }
        if chord.shift || (shiftHeld && Self.isArrow(chord.key)) { flags.insert(.maskShift) }
        if chord.option { flags.insert(.maskAlternate) }
        if chord.control { flags.insert(.maskControl) }
        if Self.isArrow(chord.key) { flags.insert([.maskSecondaryFn, .maskNumericPad]) }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            post(event)
        }
    }

    /// Types text as Unicode, whatever the keyboard layout.
    func type(_ text: String) {
        for character in text {
            let units = Array(String(character).utf16)
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
                event?.flags = []
                units.withUnsafeBufferPointer { buffer in
                    event?.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
                }
                post(event)
            }
        }
    }

    private func post(_ event: CGEvent?) { event?.post(tap: .cghidEventTap) }

    private static func isArrow(_ key: DesktopKey) -> Bool {
        switch key {
        case .left, .right, .up, .down: return true
        default: return false
        }
    }

    /// Virtual key codes; letters by their ANSI position (used only when no menu item has the shortcut).
    static func keyCode(_ key: DesktopKey) -> CGKeyCode? {
        switch key {
        case .left: return 123
        case .right: return 124
        case .down: return 125
        case .up: return 126
        case .escape: return 53
        case .returnKey: return 36
        case .tab: return 48
        case .space: return 49
        case .delete: return 51
        case .letter(let letter):
            let codes: [Character: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "z": 6, "x": 7, "c": 8, "v": 9,
                                                 "w": 13, "n": 45, "t": 17]
            return codes[Character(letter.lowercased())]
        }
    }
}
