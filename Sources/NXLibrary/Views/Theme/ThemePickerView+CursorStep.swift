import SwiftUI
import NXLibraryCore

/// The Cursor step: the lines of `CursorStyle` (up and down pick one, left and right change it) beside the
/// pointer over the home's preview, at rest and while each button is held.
extension ThemePickerView {
    // MARK: - Cursor step

    var cursorStep: some View {
        ZStack(alignment: .top) {
            header(L10n.text("Choose your cursor"),
                   L10n.text("The pointer the stick moves in Cursor mode, over your apps."))
            HStack(alignment: .top, spacing: canvas.u(50)) {
                VStack(spacing: canvas.u(8)) {
                    ForEach(Array(CursorStyle.Property.allCases.enumerated()), id: \.offset) { index, property in
                        cursorLine(property, focused: index == state.cursorRow)
                            .contentShape(Rectangle())
                            .onTapGesture { tap(index) }
                    }
                }
                .frame(width: canvas.u(600))
                cursorPreview
            }
            .padding(.top, canvas.u(230))
        }
    }

    private func cursorLine(_ property: CursorStyle.Property, focused: Bool) -> some View {
        SeleneOptionRow(icon: nil, title: property.title, about: nil, focused: focused) {
            HStack(spacing: canvas.u(6)) {
                stepButton(.chevronLeft, -1, property)
                HStack(spacing: canvas.u(8)) {
                    if let swatch = property.swatch(in: cursorDraft) {
                        Circle()
                            .fill(color(swatch))
                            .overlay(Circle().strokeBorder(SeleneTheme.ink25, lineWidth: 1))
                            .frame(width: canvas.u(16), height: canvas.u(16))
                    }
                    SeleneValueChip(text: cursorDraft.title(of: property))
                }
                stepButton(.chevron, 1, property)
            }
        }
    }

    private func stepButton(_ icon: MaterialIcon, _ delta: Int, _ property: CursorStyle.Property) -> some View {
        Button {
            if let index = CursorStyle.Property.allCases.firstIndex(of: property) { state.cursorRow = index }
            stepCursor(delta)
        } label: {
            MaterialIconView(icon, size: 20)
                .foregroundColor(SeleneTheme.ink60)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(delta < 0 ? L10n.format("Previous %@", [property.title])
                                      : L10n.format("Next %@", [property.title]))
    }

    /// The pointer at its real size over the home's preview, then the three looks side by side.
    private var cursorPreview: some View {
        VStack(alignment: .leading, spacing: canvas.u(18)) {
            ThemePreview(palette: theme.palette, wallpaperURL: cursorWallpaper, games: games, width: 820,
                         shade: settings.settings.backgroundShade, animated: false)
                .overlay(alignment: .topLeading) {
                    CursorArrowView(style: cursorDraft)
                        .offset(x: canvas.u(470) - CursorArrowView.margin, y: canvas.u(200) - CursorArrowView.margin)
                }
            HStack(spacing: canvas.u(14)) {
                cursorSample(L10n.text("At rest"), pressed: nil)
                cursorSample(L10n.text("Left click"), pressed: .left)
                cursorSample(L10n.text("Right click"), pressed: .right)
            }
        }
    }

    /// The wallpaper in use, as the home shows it.
    private var cursorWallpaper: URL? { theme.wallpaper(for: settings.settings.wallpaperID)?.url }

    /// One look of the pointer, centred on a glass tile.
    private func cursorSample(_ title: String, pressed: MouseButton?) -> some View {
        let width = canvas.u(264), height = canvas.u(140)
        let arrow = CursorArrowGeometry.bounds(height: cursorDraft.size.height)
        let shape = RoundedRectangle(cornerRadius: canvas.u(14), style: .continuous)
        return VStack(spacing: canvas.u(6)) {
            shape.fill(SeleneTheme.glass)
                .frame(width: width, height: height)
                .overlay(alignment: .topLeading) {
                    CursorArrowView(style: cursorDraft, pressed: pressed)
                        .offset(x: width / 2 - CursorArrowView.margin - arrow.width / 2,
                                y: height / 2 - CursorArrowView.margin - arrow.height / 2)
                }
                .clipShape(shape)
            Text(title).seleneFont(15).foregroundColor(SeleneTheme.ink75)
        }
    }

    private func color(_ swatch: CursorStyle.Swatch) -> Color {
        swatch.rgb.map { Color(hex: $0) } ?? SeleneTheme.focus
    }

    // MARK: - Cursor input

    func handleCursor(_ action: GamepadAction) {
        switch action {
        case .navigateUp, .navigateDown:
            let count = CursorStyle.Property.allCases.count
            if state.move(action == .navigateUp ? .up : .down, count: count) { SoundEffectService.shared.play(.focus) }
        case .navigateLeft: stepCursor(-1)
        case .navigateRight: stepCursor(1)
        case .confirm: accept()
        case .cancel: back()
        case .secondaryAction: resetCursor()
        default: break
        }
    }

    /// Left and right on the focused line.
    func stepCursor(_ delta: Int) {
        let properties = CursorStyle.Property.allCases
        cursorDraft.step(properties[min(state.cursorRow, properties.count - 1)], by: delta)
        SoundEffectService.shared.play(.focus)
    }

    /// X: the pointer as SwiftDeck ships it.
    func resetCursor() {
        guard cursorDraft != CursorStyle() else { return }
        cursorDraft = CursorStyle()
        SoundEffectService.shared.play(.click)
    }
}
