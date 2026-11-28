import NXLibraryCore
import SwiftUI

/// SwiftDeck's large pointer as a `CursorStyle` draws it: the arrow of `CursorArrowGeometry` in its body colour
/// (the held button's colour while a click is down), inside its outline, with its glow and a soft shadow. The tip
/// sits `margin` points in from the top left, where the outline and the glow have room.
struct CursorArrowView: View {
    let style: CursorStyle
    var pressed: MouseButton?
    /// Theme swatches follow the colour theme.
    @ObservedObject private var theme = ThemeStore.shared

    static let margin: CGFloat = 56
    /// Room for the largest arrow with its thickest outline and strongest glow.
    static let canvas: CGFloat = 200

    var body: some View {
        let scale = style.scale
        let outline = style.outline.width * scale
        let glow = style.glow.radius * scale
        let bounds = CursorArrowGeometry.bounds(height: style.size.height)
        let shape = CursorArrowShape(height: style.size.height)
        let body = color(style.body(pressed: pressed))
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if outline > 0 {
                    // Stroked on its centre line: the half outside the body is the visible outline.
                    shape.stroke(color(style.outlineColor), style: StrokeStyle(lineWidth: outline * 2, lineJoin: .round))
                }
                shape.fill(body)
                // A thin stroke of the body's own colour rounds its corners, as the outline's are.
                shape.stroke(body, style: StrokeStyle(lineWidth: 1.5 * scale, lineJoin: .round))
            }
            .frame(width: bounds.maxX, height: bounds.maxY, alignment: .topLeading)
            .compositingGroup()
            .shadow(color: glow > 0 ? color(style.glowColor).opacity(0.9) : .clear, radius: glow)
            .shadow(color: .black.opacity(0.35), radius: 2.5 * scale, y: 1.5 * scale)
            // A press sinks the arrow a little towards its tip, where the click lands.
            .scaleEffect(pressed == nil ? 1 : 0.9, anchor: .topLeading)
            .offset(x: Self.margin, y: Self.margin)
        }
        .frame(width: Self.canvas, height: Self.canvas, alignment: .topLeading)
        .animation(.easeOut(duration: 0.08), value: pressed)
        .allowsHitTesting(false)
    }

    private func color(_ swatch: CursorStyle.Swatch) -> Color {
        swatch.rgb.map { Color(hex: $0) } ?? SeleneTheme.focus
    }
}

/// The arrow's outline, tip at the top left of its frame.
struct CursorArrowShape: Shape {
    let height: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(CursorArrowGeometry.outline(height: height).map {
            CGPoint(x: rect.minX + $0.x, y: rect.minY + $0.y)
        })
        path.closeSubpath()
        return path
    }
}

/// What the large pointer shows now: the style chosen in Settings and the button held down.
@MainActor
final class CursorLook: ObservableObject {
    @Published var style = CursorStyle()
    @Published var pressed: MouseButton?
}

/// The pointer window's content (`DesktopOverlayController`).
struct LargePointerView: View {
    @ObservedObject var look: CursorLook

    var body: some View {
        CursorArrowView(style: look.style, pressed: look.pressed)
    }
}
