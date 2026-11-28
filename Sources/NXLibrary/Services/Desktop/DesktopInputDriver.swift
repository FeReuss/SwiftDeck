import Combine
import GameController
import NXLibraryCore

/// Reads the controller 120 times a second for TV mode, also while another app is in front
/// (`GCController.shouldMonitorBackgroundEvents`), and hands the readings to `DesktopSession`. Arcane's own
/// screens keep their input from `GameControllerService`; this driver acts only over other apps (and the
/// touchpad pointer).
@MainActor
final class DesktopInputDriver {
    static let rate: TimeInterval = 1.0 / 120

    private weak var session: DesktopSession?
    private var timer: Timer?
    private var machine = DesktopInputMachine()
    private var lastTick: TimeInterval = 0
    private var connection: AnyCancellable?

    func start(session: DesktopSession) {
        self.session = session
        GCController.shouldMonitorBackgroundEvents = true
        // Runs only while a controller is connected: nothing wakes the app without one.
        connection = GameControllerService.shared.$isGamepadConnected.removeDuplicates().sink { [weak self] connected in
            connected ? self?.startTimer() : self?.stopTimer()
        }
    }

    func stop() {
        connection = nil
        stopTimer()
    }

    private func startTimer() {
        guard timer == nil else { return }
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: Self.rate, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        machine = DesktopInputMachine()
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        defer { lastTick = now }
        guard let session, session.isEnabled,
              let pad = (GCController.current ?? GCController.controllers().first)?.extendedGamepad else { return }
        let reading = Self.reading(pad, nintendo: GameControllerService.shared.activeBrand == .nintendoSwitch)
        let layer = session.inputLayer
        let stickSteps = layer.map { DesktopControls.leftStickSteps(layer: $0, mode: session.pointerMode) } ?? false
        let events = machine.step(reading, at: now, stickSteps: stickSteps)

        // The ring appears once the press is clearly a hold (past a tap), not on every tap.
        let progress = layer == nil || layer == .passthrough ? nil
            : machine.holdProgress(of: .back, at: now).flatMap { $0 > 0.1 ? $0 : nil }
        if progress.map({ ($0 * 50).rounded() }) != session.holdProgress.map({ ($0 * 50).rounded() }) {
            session.holdProgress = progress
        }
        if !events.isEmpty || !reading.touches.isEmpty
            || hypot(reading.leftStick.dx, reading.leftStick.dy) > PointerMotion.deadzone
            || hypot(reading.rightStick.dx, reading.rightStick.dy) > PointerMotion.deadzone {
            // The controller is in use: vibration may play, and macOS's pointer hides again after a real mouse.
            ControllerHaptics.shared.noteInput()
            session.updateSystemCursor()
        }
        session.process(events, pad: reading, elapsed: min(now - lastTick, 0.05))
    }

    /// A reading by meaning (`DesktopButton`). Confirm and Cancel follow the printed labels (a Nintendo pad
    /// confirms with the right button); Back is the top button and Context the left one on every brand.
    static func reading(_ pad: GCExtendedGamepad, nintendo: Bool) -> DesktopPad {
        let face: (confirm: GCControllerButtonInput, cancel: GCControllerButtonInput,
                   back: GCControllerButtonInput, context: GCControllerButtonInput)
        if nintendo, pad.buttonA.unmappedSfSymbolsName?.hasPrefix("b.") == true {
            // Mapped by position: A is the bottom button (printed B), Y the top one (printed X).
            face = (pad.buttonB, pad.buttonA, pad.buttonY, pad.buttonX)
        } else if nintendo {
            // Mapped by label: X is the top button.
            face = (pad.buttonA, pad.buttonB, pad.buttonX, pad.buttonY)
        } else {
            face = (pad.buttonA, pad.buttonB, pad.buttonY, pad.buttonX)
        }
        var buttons = Set<DesktopButton>()
        let pressed: [(DesktopButton, GCControllerButtonInput?)] = [
            (.confirm, face.confirm), (.cancel, face.cancel), (.back, face.back), (.context, face.context),
            (.lb, pad.leftShoulder), (.rb, pad.rightShoulder), (.lt, pad.leftTrigger), (.rt, pad.rightTrigger),
            (.ls, pad.leftThumbstickButton), (.rs, pad.rightThumbstickButton),
            (.view, pad.buttonOptions), (.menu, pad.buttonMenu), (.home, pad.buttonHome),
            (.up, pad.dpad.up), (.down, pad.dpad.down), (.left, pad.dpad.left), (.right, pad.dpad.right),
        ]
        for (button, input) in pressed where input?.isPressed == true { buttons.insert(button) }

        var touches: [CGPoint] = []
        if let sense = pad as? GCDualSenseGamepad {
            if sense.touchpadButton.isPressed { buttons.insert(.touchpad) }
            touches = [sense.touchpadPrimary, sense.touchpadSecondary].compactMap(touch)
        } else if let shock = pad as? GCDualShockGamepad {
            if shock.touchpadButton.isPressed { buttons.insert(.touchpad) }
            touches = [shock.touchpadPrimary, shock.touchpadSecondary].compactMap(touch)
        }
        return DesktopPad(buttons: buttons,
                          leftStick: CGVector(dx: CGFloat(pad.leftThumbstick.xAxis.value),
                                              dy: CGFloat(pad.leftThumbstick.yAxis.value)),
                          rightStick: CGVector(dx: CGFloat(pad.rightThumbstick.xAxis.value),
                                               dy: CGFloat(pad.rightThumbstick.yAxis.value)),
                          touches: touches)
    }

    /// A finger on the touchpad, or nil: the surface reads (0, 0) without one.
    private static func touch(_ surface: GCControllerDirectionPad) -> CGPoint? {
        let point = CGPoint(x: CGFloat(surface.xAxis.value), y: CGFloat(surface.yAxis.value))
        return point == .zero ? nil : point
    }
}
