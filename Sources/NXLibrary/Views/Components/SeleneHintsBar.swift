import SwiftUI
import NXLibraryCore

struct HintItem: Identifiable {
    /// Stable across renders: the button (or glyph) and the label.
    var id: String { "\(button?.rawValue ?? glyph?.rawValue ?? "-")|\(label)" }
    var button: PromptButton?
    var glyph: MaterialIcon?
    var label: String
    var hold: String?
    /// A mouse click on the hint, when the screen has one for it.
    var action: (() -> Void)?

    init(_ button: PromptButton?, _ label: String, glyph: MaterialIcon? = nil, hold: String? = nil,
         action: (() -> Void)? = nil) {
        self.button = button
        self.glyph = glyph
        self.label = label
        self.hold = hold
        self.action = action
    }
}

extension ConnectedPad {
    init(connected: Bool, brand: GamepadBrand) {
        guard connected else { self = .none; return }
        switch brand {
        case .nintendoSwitch: self = .nintendo
        case .xbox: self = .xbox
        case .playstation: self = .playstation
        case .generic: self = .other
        }
    }
}

struct SeleneHintsBar: View {
    @Environment(\.nxAppLocale) private var localization
    @Environment(\.seleneCanvas) private var canvas
    @Environment(\.seleneShowButtonHints) private var showHints

    var left: [HintItem] = []
    var right: [HintItem] = []
    /// Every screen uses the same bottom inset.
    var bottom: CGFloat = SeleneBottomScrim.hintsBottom
    /// Extra inset before the left group (Spotlight's prompts carry Selene's 18 margin).
    var leftInset: CGFloat = 18
    /// Labels each right slot can show on this screen, left to right. A slot is
    /// as wide as its longest label, and a missing item keeps its slot, so the
    /// prompts never shift as the focus moves.
    var rightReserve: [[String]] = []

    var body: some View {
        if showHints {
            HStack(alignment: .bottom, spacing: canvas.u(22)) {
                HStack(spacing: canvas.u(22)) { ForEach(left) { item($0) } }
                    .modifier(HintPlate(visible: !left.isEmpty))
                    .padding(.leading, canvas.u(leftInset))
                Spacer(minLength: canvas.u(22))
                HStack(spacing: canvas.u(22)) {
                    ForEach(Array(rightSlots.enumerated()), id: \.offset) { slot in
                        if let hint = slot.element {
                            item(hint, reserve: reserve(slot.offset))
                        } else {
                            content(HintItem(.a, ""), reserve: reserve(slot.offset)).hidden()
                        }
                    }
                }
                .modifier(HintPlate(visible: !right.isEmpty))
            }
            .padding(.horizontal, canvas.u(64))
            .padding(.bottom, canvas.u(bottom))
            .frame(maxWidth: .infinity)
            // A soft shadow lifts the prompts off whatever art is behind them.
            .shadow(color: .black.opacity(0.5), radius: canvas.u(6), y: canvas.u(1))
        }
    }

    private var rightSlots: [HintItem?] {
        (0..<max(right.count, rightReserve.count)).map { $0 < right.count ? right[$0] : nil }
    }

    private func reserve(_ slot: Int) -> [String] {
        slot < rightReserve.count ? rightReserve[slot] : []
    }

    @ViewBuilder
    private func item(_ item: HintItem, reserve: [String] = []) -> some View {
        if let action = item.action {
            content(item, reserve: reserve).contentShape(Rectangle()).onTapGesture(perform: action)
        } else {
            content(item, reserve: reserve)
        }
    }

    private func content(_ item: HintItem, reserve: [String] = []) -> some View {
        HStack(spacing: canvas.u(8)) {
            if let button = item.button {
                SelenePromptBadge(button: button)
            } else if let glyph = item.glyph {
                badge { MaterialIconView(glyph, size: 18) }
            }
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .leading) {
                    ForEach(reserve, id: \.self) { Text(L10n.text($0, context: localization)).seleneFont(19).hidden() }
                    Text(L10n.text(item.label, context: localization))
                        .seleneFont(19)
                        .foregroundColor(SeleneTheme.ink)
                }
                if let hold = item.hold {
                    Text(hold).seleneFont(13).foregroundColor(SeleneTheme.ink75)
                }
            }
        }
        .shadow(color: .black.opacity(0.55), radius: canvas.u(4), y: canvas.u(1))
    }

    private func badge<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .foregroundColor(SeleneTheme.scrim)
            .padding(.horizontal, canvas.u(8))
            .frame(minWidth: canvas.u(30), minHeight: canvas.u(30))
            .background(RoundedRectangle(cornerRadius: canvas.u(15), style: .continuous).fill(SeleneTheme.ink))
    }
}

/// A dark, blurred plate under each group of prompts, so they read on any wallpaper, artwork or app: light
/// text on a dark plate keeps its contrast whatever is beneath it.
private struct HintPlate: ViewModifier {
    @Environment(\.seleneCanvas) private var canvas
    let visible: Bool

    func body(content: Content) -> some View {
        if visible {
            content
                .padding(.horizontal, canvas.u(16))
                .padding(.vertical, canvas.u(8))
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .background(Capsule(style: .continuous).fill(.ultraThinMaterial))
                        .environment(\.colorScheme, .dark)
                )
        } else {
            content
        }
    }
}
