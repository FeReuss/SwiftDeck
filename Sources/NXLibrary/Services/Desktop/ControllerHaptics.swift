import CoreHaptics
import GameController

/// A soft pulse of the controller as the focus moves, a firmer one when something is chosen (Settings →
/// Controllers → Vibration). Only while the controller is in use: a pad lying on the table never buzzes because
/// the mouse or the keyboard moved the focus.
@MainActor
final class ControllerHaptics {
    static let shared = ControllerHaptics()

    enum Strength {
        case move, choose

        var intensity: Float { self == .move ? 0.42 : 0.75 }
        var sharpness: Float { self == .move ? 0.75 : 0.55 }
        var duration: TimeInterval { self == .move ? 0.028 : 0.05 }
    }

    var isEnabled = true
    private var engine: CHHapticEngine?
    private weak var controller: GCController?
    private var lastInput: TimeInterval = -.infinity
    private var lastPulse: TimeInterval = -.infinity

    /// How long after the last controller input a pulse may still play.
    static let inputWindow: TimeInterval = 3
    /// A held stick repeats faster than a pulse is worth feeling.
    static let spacing: TimeInterval = 0.04

    /// Called on every controller input, so focus moves from the mouse or the keyboard stay still.
    func noteInput() { lastInput = ProcessInfo.processInfo.systemUptime }

    func pulse(_ strength: Strength = .move) {
        let now = ProcessInfo.processInfo.systemUptime
        guard isEnabled, now - lastInput < Self.inputWindow, now - lastPulse >= Self.spacing,
              let engine = currentEngine() else { return }
        lastPulse = now
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: strength.intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: strength.sharpness),
        ], relativeTime: 0, duration: strength.duration)
        do {
            let player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            // A controller without haptics, or an engine that stopped: drop it and try a new one next time.
            self.engine = nil
        }
    }

    /// One engine for the controller in use, made again when another controller takes over or the engine resets.
    private func currentEngine() -> CHHapticEngine? {
        let current = GCController.current ?? GCController.controllers().first
        if current !== controller || engine == nil {
            engine?.stop()
            controller = current
            engine = current?.haptics?.createEngine(withLocality: .default)
            engine?.isAutoShutdownEnabled = true
            engine?.resetHandler = { [weak self] in
                Task { @MainActor in self?.engine = nil }
            }
            try? engine?.start()
        }
        return engine
    }
}
