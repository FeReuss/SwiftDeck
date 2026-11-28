import CoreGraphics
import Foundation

/// How SwiftDeck's large pointer looks in Cursor mode: its size, its colour at rest and while each button is held,
/// its outline and its glow. Chosen on the Theme screen's last step (Menu → Theme, after the background) or from
/// Settings → TV mode → Cursor; the overlay draws it (`CursorArrowView`).
public struct CursorStyle: Codable, Equatable, Sendable {
    public var size: Size = .medium
    public var fill: Swatch = .black
    public var leftClick: Swatch = .blue
    public var rightClick: Swatch = .orange
    public var outline: Outline = .medium
    public var outlineColor: Swatch = .white
    public var glow: Glow = .soft
    public var glowColor: Swatch = .theme

    public init() {}

    /// The arrow's height, from its tip to the end of its tail, in points.
    public enum Size: String, Codable, CaseIterable, Sendable {
        case small, medium, large, extraLarge

        public var height: CGFloat {
            switch self {
            case .small: return 34
            case .medium: return 46
            case .large: return 60
            case .extraLarge: return 78
            }
        }

        public var title: String {
            switch self {
            case .small: return L10n.text("Small")
            case .medium: return L10n.text("Medium")
            case .large: return L10n.text("Large")
            case .extraLarge: return L10n.text("Extra large")
            }
        }
    }

    /// The outline's width around the arrow at the medium size; it grows and shrinks with the arrow.
    public enum Outline: String, Codable, CaseIterable, Sendable {
        case none, thin, medium, thick

        public var width: CGFloat {
            switch self {
            case .none: return 0
            case .thin: return 2.5
            case .medium: return 4.5
            case .thick: return 6.5
            }
        }

        public var title: String {
            switch self {
            case .none: return L10n.text("None")
            case .thin: return L10n.text("Thin")
            case .medium: return L10n.text("Medium")
            case .thick: return L10n.text("Thick")
            }
        }
    }

    /// The halo around the arrow, so it stays visible on any picture.
    public enum Glow: String, Codable, CaseIterable, Sendable {
        case off, soft, strong

        /// The blur radius at the medium size.
        public var radius: CGFloat {
            switch self {
            case .off: return 0
            case .soft: return 9
            case .strong: return 18
            }
        }

        public var title: String {
            switch self {
            case .off: return L10n.text("Off")
            case .soft: return L10n.text("Soft")
            case .strong: return L10n.text("Strong")
            }
        }
    }

    /// The colours the pointer can take. Theme follows the colour theme's focus colour.
    public enum Swatch: String, Codable, CaseIterable, Sendable {
        case theme, black, white, gray, red, orange, yellow, green, teal, blue, purple, pink

        /// 0xRRGGBB, or nil for Theme (the view reads the theme's focus colour).
        public var rgb: UInt32? {
            switch self {
            case .theme: return nil
            case .black: return 0x111114
            case .white: return 0xFFFFFF
            case .gray: return 0x8E8E93
            case .red: return 0xFF453A
            case .orange: return 0xFF9F0A
            case .yellow: return 0xFFD60A
            case .green: return 0x32D74B
            case .teal: return 0x40C8E0
            case .blue: return 0x0A84FF
            case .purple: return 0xBF5AF2
            case .pink: return 0xFF375F
            }
        }

        public var title: String {
            switch self {
            case .theme: return L10n.text("Theme color")
            case .black: return L10n.text("Black")
            case .white: return L10n.text("White")
            case .gray: return L10n.text("Gray")
            case .red: return L10n.text("Red")
            case .orange: return L10n.text("Orange")
            case .yellow: return L10n.text("Yellow")
            case .green: return L10n.text("Green")
            case .teal: return L10n.text("Teal")
            case .blue: return L10n.text("Blue")
            case .purple: return L10n.text("Purple")
            case .pink: return L10n.text("Pink")
            }
        }
    }

    /// One line of the Cursor step, in screen order.
    public enum Property: String, CaseIterable, Sendable {
        case size, fill, leftClick, rightClick, outline, outlineColor, glow, glowColor

        public var title: String {
            switch self {
            case .size: return L10n.text("Size")
            case .fill: return L10n.text("Color")
            case .leftClick: return L10n.text("Left click")
            case .rightClick: return L10n.text("Right click")
            case .outline: return L10n.text("Outline")
            case .outlineColor: return L10n.text("Outline color")
            case .glow: return L10n.text("Glow")
            case .glowColor: return L10n.text("Glow color")
            }
        }

        /// The colour this line chooses, for its swatch; nil for the lines that choose a size or a strength.
        public func swatch(in style: CursorStyle) -> Swatch? {
            switch self {
            case .fill: return style.fill
            case .leftClick: return style.leftClick
            case .rightClick: return style.rightClick
            case .outlineColor: return style.outlineColor
            case .glowColor: return style.glowColor
            case .size, .outline, .glow: return nil
            }
        }
    }

    /// The value a line shows.
    public func title(of property: Property) -> String {
        switch property {
        case .size: return size.title
        case .outline: return outline.title
        case .glow: return glow.title
        default: return property.swatch(in: self)?.title ?? ""
        }
    }

    /// Left and right on a line: its value `delta` steps away, wrapping at both ends.
    public mutating func step(_ property: Property, by delta: Int) {
        switch property {
        case .size: size = Self.stepped(size, delta)
        case .fill: fill = Self.stepped(fill, delta)
        case .leftClick: leftClick = Self.stepped(leftClick, delta)
        case .rightClick: rightClick = Self.stepped(rightClick, delta)
        case .outline: outline = Self.stepped(outline, delta)
        case .outlineColor: outlineColor = Self.stepped(outlineColor, delta)
        case .glow: glow = Self.stepped(glow, delta)
        case .glowColor: glowColor = Self.stepped(glowColor, delta)
        }
    }

    /// The arrow's scale against the medium size, which the outline and the glow are measured at.
    public var scale: CGFloat { size.height / Size.medium.height }

    /// The colour of the arrow's body: the held button's colour while a button is down.
    public func body(pressed: MouseButton?) -> Swatch {
        switch pressed {
        case .left?: return leftClick
        case .right?: return rightClick
        default: return fill
        }
    }

    private static func stepped<Value: CaseIterable & Equatable>(_ value: Value, _ delta: Int) -> Value {
        let all = Array(Value.allCases)
        let index = all.firstIndex(of: value) ?? 0
        return all[((index + delta) % all.count + all.count) % all.count]
    }

    private enum CodingKeys: String, CodingKey {
        case size, fill, leftClick, rightClick, outline, outlineColor, glow, glowColor
    }

    /// Every field falls back to its default on its own: an older file, or a value a newer build wrote, keeps the
    /// rest of the style.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = CursorStyle()
        size = (try? c.decodeIfPresent(Size.self, forKey: .size)) ?? defaults.size
        fill = (try? c.decodeIfPresent(Swatch.self, forKey: .fill)) ?? defaults.fill
        leftClick = (try? c.decodeIfPresent(Swatch.self, forKey: .leftClick)) ?? defaults.leftClick
        rightClick = (try? c.decodeIfPresent(Swatch.self, forKey: .rightClick)) ?? defaults.rightClick
        outline = (try? c.decodeIfPresent(Outline.self, forKey: .outline)) ?? defaults.outline
        outlineColor = (try? c.decodeIfPresent(Swatch.self, forKey: .outlineColor)) ?? defaults.outlineColor
        glow = (try? c.decodeIfPresent(Glow.self, forKey: .glow)) ?? defaults.glow
        glowColor = (try? c.decodeIfPresent(Swatch.self, forKey: .glowColor)) ?? defaults.glowColor
    }
}

/// The arrow's outline: an isosceles head with a tail along its axis, symmetric about that axis and tilted so its
/// left edge stands upright, as pointers are drawn. Points are in a box whose top left is the tip, y down.
public enum CursorArrowGeometry {
    /// Half the angle at the tip.
    static let halfAngle: CGFloat = 22 * .pi / 180
    /// The tail's half width and length past the head, against the head's length along its axis.
    static let tailHalfWidth: CGFloat = 0.1
    static let tailLength: CGFloat = 0.46

    /// The outline for an arrow `height` points tall (tip to the end of the tail), tip at (0, 0). The tail ends
    /// in a half circle; `arcSteps` points draw it.
    public static func outline(height: CGFloat, arcSteps: Int = 10) -> [CGPoint] {
        let head = height / unitHeight
        let half = head * tan(halfAngle)
        let tail = head * tailHalfWidth
        let end = head * (1 + tailLength) - tail
        // Along the axis (u) and across it (v), then turned: the axis points down and to the right.
        var local: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: head, y: half), CGPoint(x: head, y: tail),
                                CGPoint(x: end, y: tail)]
        for step in 1..<arcSteps {
            let angle = CGFloat.pi / 2 - CGFloat.pi * CGFloat(step) / CGFloat(arcSteps)
            local.append(CGPoint(x: end + tail * cos(angle), y: tail * sin(angle)))
        }
        local += [CGPoint(x: end, y: -tail), CGPoint(x: head, y: -tail), CGPoint(x: head, y: -half)]
        return local.map(turn)
    }

    /// The box the arrow fills, tip at its origin.
    public static func bounds(height: CGFloat) -> CGRect {
        outline(height: height).reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
    }

    /// The height of an arrow whose head is 1 long along its axis.
    private static var unitHeight: CGFloat {
        let tail = tailHalfWidth
        // The lowest point is the end of the tail's half circle.
        return (1 + tailLength - tail) * cos(halfAngle) + tail
    }

    private static func turn(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * sin(halfAngle) + point.y * cos(halfAngle),
                y: point.x * cos(halfAngle) - point.y * sin(halfAngle))
    }
}
