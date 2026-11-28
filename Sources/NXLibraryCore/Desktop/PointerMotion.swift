import CoreGraphics
import Foundation

/// How fast the stick moves the pointer (Settings → TV mode).
public enum PointerSpeed: String, Codable, CaseIterable, Identifiable, Sendable {
    case slow, normal, fast

    public var id: String { rawValue }

    /// Points per second at full tilt.
    public var maximum: CGFloat {
        switch self {
        case .slow: return 900
        case .normal: return 1500
        case .fast: return 2300
        }
    }

    public var title: String {
        switch self {
        case .slow: return L10n.text("Slow")
        case .normal: return L10n.text("Normal")
        case .fast: return L10n.text("Fast")
        }
    }
}

/// How far one slide across the whole DualSense touchpad moves the pointer (Settings → TV mode).
public enum TouchpadSensitivity: String, Codable, CaseIterable, Identifiable, Sendable {
    case veryLow, low, normal, high, veryHigh

    public var id: String { rawValue }

    /// Points the pointer moves across the touchpad's whole width.
    public var span: CGFloat {
        switch self {
        case .veryLow: return 220
        case .low: return 360
        case .normal: return 520
        case .high: return 760
        case .veryHigh: return 1100
        }
    }

    public var title: String {
        switch self {
        case .veryLow: return L10n.text("Very low")
        case .low: return L10n.text("Low")
        case .normal: return L10n.text("Normal")
        case .high: return L10n.text("High")
        case .veryHigh: return L10n.text("Very high")
        }
    }
}

/// Stick and touchpad readings → pointer and scroll movement. Screen deltas are in points with y down (Quartz).
public enum PointerMotion {
    public static let deadzone: CGFloat = 0.14
    /// Steeper than linear: fine moves near the centre, speed at the edge.
    public static let curve: CGFloat = 2.2
    /// Pixels per second of scroll at full tilt of the right stick.
    public static let scrollMaximum: CGFloat = 2200
    /// Finger movements smaller than this (in touchpad units) are the sensor's noise, not a slide.
    public static let touchNoise: CGFloat = 0.003

    /// A radial deadzone, rescaled so the edge of the deadzone is 0, then curved. y stays up.
    public static func shaped(_ stick: CGVector, deadzone: CGFloat = deadzone) -> CGVector {
        let magnitude = min(hypot(stick.dx, stick.dy), 1)
        guard magnitude > deadzone else { return .zero }
        let scaled = pow((magnitude - deadzone) / (1 - deadzone), curve)
        let unit = CGVector(dx: stick.dx / hypot(stick.dx, stick.dy), dy: stick.dy / hypot(stick.dx, stick.dy))
        return CGVector(dx: unit.dx * scaled, dy: unit.dy * scaled)
    }

    /// The pointer's move over `elapsed` seconds, y down.
    public static func pointerDelta(_ stick: CGVector, speed: PointerSpeed, elapsed: TimeInterval) -> CGVector {
        let v = shaped(stick)
        let distance = speed.maximum * CGFloat(elapsed)
        return CGVector(dx: v.dx * distance, dy: -v.dy * distance)
    }

    /// The scroll over `elapsed` seconds, in pixels, as a wheel reports it: positive dy shows what is above
    /// (stick up), positive dx what is to the left (stick left).
    public static func scrollDelta(_ stick: CGVector, elapsed: TimeInterval) -> CGVector {
        let v = shaped(stick)
        let distance = scrollMaximum * CGFloat(elapsed)
        return CGVector(dx: -v.dx * distance, dy: v.dy * distance)
    }

    /// The pointer's move between two touchpad readings of the same finger, y down; nil when the finger just
    /// landed or lifted (a jump, not a slide) or barely moved. The touchpad reads (0, 0) without a finger.
    public static func touchDelta(from previous: CGPoint?, to current: CGPoint?,
                                  sensitivity: TouchpadSensitivity = .normal) -> CGVector? {
        guard let previous, let current, previous != .zero, current != .zero else { return nil }
        let dx = current.x - previous.x
        let dy = current.y - previous.y
        let distance = hypot(dx, dy)
        guard distance < 0.5, distance >= touchNoise else { return nil }
        return CGVector(dx: dx * sensitivity.span / 2, dy: -dy * sensitivity.span / 2)
    }
}
