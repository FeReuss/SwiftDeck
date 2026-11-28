import NXLibraryCore
import SwiftUI

/// The on-screen keyboard (`OnScreenKeyboard`), shared by TV mode's overlay and Arcane's own search fields.
/// Sizes are in points so it reads the same over any app; a key's width follows its units.
struct OnScreenKeyboardView: View {
    let keyboard: OnScreenKeyboard
    var keyHeight: CGFloat = 52
    var spacing: CGFloat = 8
    /// False while something else holds the focus (the search's results): no key is lit then.
    var hasFocus = true

    private var widestRow: Double { keyboard.rows.map { $0.reduce(0) { $0 + $1.width } }.max() ?? 1 }

    var body: some View {
        GeometryReader { proxy in
            let unit = (proxy.size.width - 32) / widestRow
            VStack(spacing: spacing) {
                ForEach(Array(keyboard.rows.enumerated()), id: \.offset) { rowIndex, row in
                    HStack(spacing: 0) {
                        ForEach(Array(row.enumerated()), id: \.offset) { column, key in
                            keyView(key, focused: hasFocus && rowIndex == keyboard.row
                                        && column == min(keyboard.column, row.count - 1))
                                .padding(.horizontal, spacing / 2)
                                .frame(width: unit * key.width)
                        }
                    }
                }
            }
            .padding(16)
            .frame(width: proxy.size.width)
        }
        .frame(height: CGFloat(keyboard.rows.count) * (keyHeight + spacing) - spacing + 32)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(SeleneTheme.glassSolid))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(SeleneTheme.ink15, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 8)
    }

    private func keyView(_ key: KeyboardKey, focused: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(focused ? SeleneTheme.focus : SeleneTheme.ink.opacity(isAccent(key) ? 0.16 : 0.09))
            label(key)
                .foregroundColor(focused ? SeleneTheme.onFocus : SeleneTheme.ink)
        }
        .frame(height: keyHeight)
        .scaleEffect(focused ? 1.06 : 1)
        .animation(SeleneTheme.quick, value: focused)
    }

    @ViewBuilder
    private func label(_ key: KeyboardKey) -> some View {
        switch key {
        case .character: Text(keyboard.label(for: key)).font(.system(size: 22, weight: .medium))
        case .space: Image(systemName: "space").font(.system(size: 20, weight: .medium))
        case .delete: Image(systemName: "delete.left").font(.system(size: 20, weight: .medium))
        case .returnKey: Image(systemName: "return").font(.system(size: 20, weight: .medium))
        case .shift:
            Image(systemName: keyboard.shifted ? "shift.fill" : "shift").font(.system(size: 20, weight: .medium))
        case .symbols: Text(keyboard.symbols ? "abc" : "?123").font(.system(size: 18, weight: .semibold))
        case .caretLeft: Image(systemName: "arrow.left").font(.system(size: 18, weight: .medium))
        case .caretRight: Image(systemName: "arrow.right").font(.system(size: 18, weight: .medium))
        case .hide: Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 18, weight: .medium))
        }
    }

    private func isAccent(_ key: KeyboardKey) -> Bool {
        if case .character = key { return false }
        return key != .space
    }
}
