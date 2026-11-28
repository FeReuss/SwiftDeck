import CoreGraphics
import Foundation

/// A small picture of what a window shows (Settings → Look → Adaptive text contrast): the relative luminance of
/// each pixel (0 black … 1 white) and how much of it SwiftDeck drew (alpha), top row first. One pixel covers
/// `scale` points of the window.
public struct LuminanceMap: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let scale: CGFloat
    let luminance: [Float]
    let alpha: [Float]

    public init(width: Int, height: Int, scale: CGFloat, luminance: [Float], alpha: [Float]) {
        precondition(luminance.count == width * height && alpha.count == width * height)
        self.width = width
        self.height = height
        self.scale = scale
        self.luminance = luminance
        self.alpha = alpha
    }

    /// From premultiplied RGBA8 pixels. `bottomUp`: the first row in memory is the picture's bottom row, as
    /// Core Animation renders a flipped view into a bitmap context.
    public init(rgba: [UInt8], width: Int, height: Int, scale: CGFloat, bottomUp: Bool) {
        var luminance = [Float](repeating: 0, count: width * height)
        var alpha = [Float](repeating: 0, count: width * height)
        for memoryRow in 0..<height {
            let row = bottomUp ? height - 1 - memoryRow : memoryRow
            for column in 0..<width {
                let at = (memoryRow * width + column) * 4
                let a = Float(rgba[at + 3]) / 255
                let index = row * width + column
                alpha[index] = a
                guard a > 0 else { continue }
                // Un-premultiplied, then WCAG's relative luminance.
                let red = Double(rgba[at]) / 255 / Double(a)
                let green = Double(rgba[at + 1]) / 255 / Double(a)
                let blue = Double(rgba[at + 2]) / 255 / Double(a)
                luminance[index] = Float(AdaptiveInk.relativeLuminance(red: red, green: green, blue: blue))
            }
        }
        self.init(width: width, height: height, scale: scale, luminance: luminance, alpha: alpha)
    }

    /// The mean luminance inside a frame (window points, y down), weighted by how much of each pixel the frame
    /// covers. nil when the frame is off the map or mostly not drawn by SwiftDeck (another app shows through).
    public func average(in frame: CGRect) -> Double? {
        guard frame.width > 0, frame.height > 0 else { return nil }
        let minX = frame.minX / scale, maxX = frame.maxX / scale
        let minY = frame.minY / scale, maxY = frame.maxY / scale
        let top = max(0, Int(minY.rounded(.down))), bottom = min(height, Int(maxY.rounded(.up)))
        let left = max(0, Int(minX.rounded(.down))), right = min(width, Int(maxX.rounded(.up)))
        // A frame off the picture (or past its edge) reads nothing.
        guard top < bottom, left < right else { return nil }
        let rows = top..<bottom, columns = left..<right
        var weight = 0.0, light = 0.0, cover = 0.0
        for row in rows {
            let rowShare = min(maxY, CGFloat(row + 1)) - max(minY, CGFloat(row))
            for column in columns {
                let share = Double(rowShare * (min(maxX, CGFloat(column + 1)) - max(minX, CGFloat(column))))
                guard share > 0 else { continue }
                let index = row * width + column
                weight += share
                cover += share * Double(alpha[index])
                light += share * Double(alpha[index]) * Double(luminance[index])
            }
        }
        guard weight > 0, cover / weight >= 0.5 else { return nil }
        return light / cover
    }
}

/// The gray a label takes for the most legible contrast with what is behind it: one gray per label (never per
/// character), from a fixed scale between white and black. Primary text goes to the extreme of the side with more
/// contrast; secondary text to the least extreme gray of that side that still reaches its target, so labels keep
/// their hierarchy. A label keeps its gray until another is clearly better, so it does not flicker at the edge.
public enum AdaptiveInk {
    /// The grays a label may take, white to black.
    public static let scale: [Double] = [1, 0.9, 0.8, 0.7, 0.6, 0.4, 0.3, 0.2, 0.1, 0]

    /// How much of a label's frame its own glyphs cover, taken out of the measured background.
    public static let glyphCoverage = 0.18

    /// A label switches only when the other side gives at least this much more contrast.
    static let hysteresis = 1.6

    /// WCAG 2 relative luminance of an sRGB colour (components 0…1).
    public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    public static func luminance(gray: Double) -> Double { relativeLuminance(red: gray, green: gray, blue: gray) }

    /// WCAG contrast ratio of two luminances, 1…21.
    public static func contrast(_ a: Double, _ b: Double) -> Double {
        (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The background under a label from the mean measured over its frame, its own glyphs (of luminance
    /// `text`) taken out.
    public static func background(measured: Double, text: Double, coverage: Double = glyphCoverage) -> Double {
        min(max((measured - text * coverage) / (1 - coverage), 0), 1)
    }

    /// The contrast a label of `emphasis` (1 primary, 0.75 secondary, 0.6 tertiary, less decorative) asks for.
    static func target(emphasis: Double) -> Double {
        switch emphasis {
        case 0.95...: return 21
        case 0.8...: return 7
        case 0.55...: return 4.5
        default: return 3
        }
    }

    /// The gray for a label of `emphasis` on a background of luminance `background`. `current` is the label's gray
    /// now, if it has one.
    public static func gray(on background: Double, emphasis: Double, current: Double? = nil) -> Double {
        let light = contrast(luminance(gray: 1), background), dark = contrast(luminance(gray: 0), background)
        var lightSide = light >= dark
        if let current {
            // Stay on the current side unless the other is clearly better.
            let currentLight = current >= 0.5
            let mine = currentLight ? light : dark, other = currentLight ? dark : light
            if other < mine * hysteresis { lightSide = currentLight }
        }
        let side = scale.filter { lightSide ? $0 >= 0.5 : $0 < 0.5 }
            .sorted { lightSide ? $0 > $1 : $0 < $1 } // most extreme first
        let needed = target(emphasis: emphasis)
        // The least extreme gray that still reaches the target; the extreme when none does.
        return side.last { contrast(luminance(gray: $0), background) >= needed } ?? side[0]
    }
}
