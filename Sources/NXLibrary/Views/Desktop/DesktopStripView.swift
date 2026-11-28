import AppKit
import NXLibraryCore
import SwiftUI

/// A strip of square slots across the screen, as Zelda's quick select: a title above, the chosen slot lit with
/// the theme's colour, its name below. The tools (Menu), the edits (RT) and the quick menu (Home) all use it.
struct DesktopStripView: View {
    struct Slot {
        enum Picture {
            case symbol(String)
            case image(NSImage?)
        }

        let title: String
        let picture: Picture
        /// A small mark on the slot (the app in front, a game).
        var badge: String?
    }

    let title: String
    let slots: [Slot]
    let selection: Int
    /// The name under the strip while an item waits for a second A.
    var armedText: String?

    static let slot: CGFloat = 104
    static let spacing: CGFloat = 14

    var body: some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(SeleneTheme.focus)
                .shadow(color: .black.opacity(0.6), radius: 4)
            GeometryReader { proxy in
                let pitch = Self.slot + Self.spacing
                let total = CGFloat(slots.count) * pitch - Self.spacing
                // The chosen slot stays in view: the row slides once it would leave the band.
                let centre = proxy.size.width / 2
                let ideal = centre - (CGFloat(selection) * pitch + Self.slot / 2)
                let offset = total <= proxy.size.width - 80 ? (proxy.size.width - total) / 2
                    : min(40, max(proxy.size.width - 40 - total, ideal))
                HStack(spacing: Self.spacing) {
                    ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                        slotView(slot, selected: index == selection)
                    }
                }
                .offset(x: offset)
                .frame(height: proxy.size.height)
                .animation(SeleneTheme.quick, value: selection)
            }
            .frame(height: Self.slot + 28)
            .background(
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.72), .black.opacity(0.72), .black.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .overlay(Rectangle().fill(SeleneTheme.ink.opacity(0.08)).frame(height: 1), alignment: .top)
                    .overlay(Rectangle().fill(SeleneTheme.ink.opacity(0.08)).frame(height: 1), alignment: .bottom)
            )
            Text(armedText ?? (slots.indices.contains(selection) ? slots[selection].title : ""))
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(armedText == nil ? SeleneTheme.ink : SeleneTheme.danger)
                .shadow(color: .black.opacity(0.7), radius: 4)
            Rectangle().fill(SeleneTheme.focus).frame(width: 220, height: 2).opacity(0.7)
        }
    }

    private func slotView(_ slot: Slot, selected: Bool) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(selected ? 0.55 : 0.4))
            Group {
                switch slot.picture {
                case .symbol(let name):
                    Image(systemName: name).font(.system(size: 38, weight: .medium)).foregroundColor(SeleneTheme.ink)
                case .image(let image):
                    if let image {
                        Image(nsImage: image).resizable().interpolation(.high).frame(width: 68, height: 68)
                    } else {
                        Image(systemName: "app").font(.system(size: 38)).foregroundColor(SeleneTheme.ink60)
                    }
                }
            }
            .frame(width: Self.slot, height: Self.slot)
            if let badge = slot.badge {
                Image(systemName: badge).font(.system(size: 13, weight: .bold)).foregroundColor(SeleneTheme.focus)
                    .padding(7)
            }
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? SeleneTheme.focus : SeleneTheme.ink.opacity(0.18), lineWidth: selected ? 3 : 1)
        }
        .frame(width: Self.slot, height: Self.slot)
        .shadow(color: selected ? SeleneTheme.focusGlowStrong : .clear, radius: 12)
        .scaleEffect(selected ? 1.06 : 1)
        .animation(SeleneTheme.quick, value: selected)
    }
}
