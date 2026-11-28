import AppKit
import NXLibraryCore
import SwiftUI

/// What TV mode draws over an app (`DesktopOverlayController`): the status bar over the menu bar's strip, square
/// corners over the window's rounded ones, the button hints (for a moment, then they step aside), and while they
/// are open the focus ring, the strips, the keyboard and the search. Over a game it draws only the quick menu.
/// Everything here ignores the mouse; the controller drives it.
struct DesktopOverlayView: View {
    @ObservedObject var session: DesktopSession
    @ObservedObject private var controller = GameControllerService.shared
    /// Read live: changing Button names in Settings changes the prompts over apps at once.
    @ObservedObject var settings: AppSettingsStore

    private var buttonNames: ButtonNameStyle { settings.settings.buttonNames }

    private var nintendo: Bool {
        DesktopButton.nintendoPrompts(style: buttonNames,
                                      connected: ConnectedPad(connected: controller.isGamepadConnected,
                                                              brand: controller.activeBrand))
    }

    var body: some View {
        GeometryReader { proxy in
            let area = Self.local(session.appArea, in: session.screenFrame)
            ZStack(alignment: .topLeading) {
                // Over SwiftDeck's own dialog only the hints show.
                if session.isAppInFront && !session.isGameInFront {
                    frame(area: area, size: proxy.size)
                    if let ring = session.focusRing, session.layer == .app {
                        FocusRingView(frame: Self.local(ring, in: session.screenFrame))
                    }
                }
                layerContent(area: area)
                if let progress = session.holdProgress { holdToClose(progress, area: area) }
                if let toast = session.toast { toastView(toast, area: area) }
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    SeleneHintsBar(left: hints, right: [])
                        .opacity(session.layer != .app || session.hintsShown || session.dialog != nil ? 1 : 0)
                        .animation(.easeInOut(duration: 0.35), value: session.hintsShown)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .environment(\.seleneButtonNames, buttonNames)
        .seleneCanvasRoot()
        .animation(SeleneTheme.quick, value: session.layer)
        .animation(SeleneTheme.quick, value: session.focusRing)
        .animation(SeleneTheme.quick, value: session.toast)
        .preferredColorScheme(.dark)
    }

    /// A global AppKit rectangle in this view's coordinates: from the top left of SwiftDeck's screen, y down.
    static func local(_ rect: CGRect, in screen: CGRect) -> CGRect { DesktopLayout.local(rect, in: screen) }

    // MARK: Frame

    /// Everything outside the app area (the menu bar's strip, a Dock that does not hide) is SwiftDeck's, and the
    /// window corners are squared off so the app reaches the screen's edges as one flat picture.
    private func frame(area: CGRect, size: CGSize) -> some View {
        // Panes in AppKit's space (the session's order: the first is the top one of a vertical split), then here.
        // While the split picker is open the second half is its own.
        let panes = session.paneRects.map { Self.local($0, in: session.screenFrame) }
        return ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(area)
            }
            .fill(Color.black, style: FillStyle(eoFill: true))
            if panes.count == 2 {
                // The gap between two panes.
                Path { path in
                    path.addRect(area)
                    panes.forEach { path.addRect($0) }
                }
                .fill(Color.black, style: FillStyle(eoFill: true))
            }
            ForEach(Array(panes.enumerated()), id: \.offset) { _, pane in
                SquareCorners(rect: pane)
            }
            if session.panes.count == 2, panes.indices.contains(session.activePane) {
                // The pane the controller drives, outlined in the theme's focus colour.
                let active = panes[session.activePane]
                RoundedRectangle(cornerRadius: DesktopLayout.cornerCover, style: .continuous)
                    .strokeBorder(SeleneTheme.focus.opacity(0.85), lineWidth: 3)
                    .frame(width: active.width, height: active.height)
                    .position(x: active.midX, y: active.midY)
                    .animation(SeleneTheme.quick, value: session.activePane)
            }
            statusBar
                .frame(width: size.width, height: max(area.minY, 0))
        }
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if let icon = session.frontIcon {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
            }
            Text(session.frontName).font(.system(size: 13, weight: .semibold)).foregroundColor(SeleneTheme.ink)
            if session.panes.count == 2 {
                Text(L10n.text("Split screen")).font(.system(size: 12)).foregroundColor(SeleneTheme.ink60)
            }
            if session.shiftHeld {
                Text(L10n.text("Selecting")).font(.system(size: 12, weight: .semibold)).foregroundColor(SeleneTheme.focus)
            }
            Spacer()
            Text(session.pointerMode.title).font(.system(size: 12)).foregroundColor(SeleneTheme.ink60)
            StatusItemsView(settings: settings, battery: 11, spacing: 10)
                .font(.system(size: 13, weight: .semibold))
        }
        .padding(.horizontal, 14)
    }

    // MARK: Layers

    @ViewBuilder
    private func layerContent(area: CGRect) -> some View {
        switch session.layer {
        case .keyboard:
            OnScreenKeyboardView(keyboard: session.keyboard)
                .frame(width: min(area.width * 0.8, 1100))
                // At the bottom it stands clear of the button hints (the keyboard is 324 points tall).
                .position(x: area.midX, y: session.keyboardAtTop ? area.minY + 180 : area.maxY - 260)
                .transition(.move(edge: session.keyboardAtTop ? .top : .bottom).combined(with: .opacity))
        case .toolMenu:
            if let menu = session.toolMenu {
                strip(L10n.text("Tools"), slots: menu.items.map { .init(title: $0.title, picture: .symbol(Self.symbol(for: $0))) },
                      selection: menu.index, area: area)
            }
        case .editMenu:
            if let menu = session.editMenu {
                strip(L10n.text("Edit"), slots: menu.items.map { .init(title: $0.title, picture: .symbol(Self.symbol(for: $0))) },
                      selection: menu.index, area: area)
            }
        case .quickMenu:
            if let menu = session.quickMenu {
                ZStack {
                    strip(AppIdentity.name, slots: menu.items.map(quickSlot), selection: menu.index, area: area,
                          armed: armedText(menu.armed))
                    if let volume = session.volume {
                        VolumeBar(level: volume).position(x: area.midX, y: area.midY - 150)
                    }
                    if session.isGameInFront {
                        // A full-screen game has no status bar: the time and the batteries show over it here.
                        StatusItemsView(settings: settings, battery: 17, spacing: 14)
                            .font(.system(size: 20, weight: .semibold))
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .background(Capsule().fill(Color.black.opacity(0.75)))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(.top, 28).padding(.trailing, 32)
                    }
                }
            }
        case .search:
            DesktopSearchView(search: session.search)
                .frame(width: min(area.width * 0.7, 1000))
                .position(x: area.midX, y: area.midY)
                .transition(.opacity)
        case .picker:
            if let grid = session.picker, let catalog = session.catalog, session.paneRects.count == 2 {
                let rect = Self.local(session.paneRects[1], in: session.screenFrame)
                SplitPickerView(grid: grid, catalog: catalog, cell: DesktopSession.pickerCell)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                    .transition(.opacity)
            }
        case .app, .passthrough:
            EmptyView()
        }
    }

    private func strip(_ title: String, slots: [DesktopStripView.Slot], selection: Int, area: CGRect,
                       armed: String? = nil) -> some View {
        ZStack {
            // The app or game under the strip dims, as Zelda's world does under its quick select.
            Color.black.opacity(0.35)
            DesktopStripView(title: title, slots: slots, selection: selection, armedText: armed)
                .frame(width: area.width)
        }
        .transition(.opacity)
    }

    private func quickSlot(_ item: QuickMenuItem) -> DesktopStripView.Slot {
        switch item {
        case .app(let pid):
            let app = session.switcher[pid]
            let front = pid == session.front?.processIdentifier
            return .init(title: app?.name ?? "", picture: .image(app?.icon),
                         badge: front ? "play.fill" : (app?.isGame == true ? "gamecontroller.fill" : nil))
        case .home:
            return .init(title: L10n.format("%@ home", [AppIdentity.name]), picture: .symbol("house"))
        case .close:
            return .init(title: L10n.format("Close %@", [session.frontName]), picture: .symbol("xmark.circle"))
        case .sleep:
            return .init(title: L10n.text("Sleep"), picture: .symbol("moon.zzz"))
        }
    }

    private func armedText(_ item: QuickMenuItem?) -> String? {
        switch item {
        case .close: return L10n.format("Press A again to close %@", [session.frontName])
        case .sleep: return L10n.text("Press A again to put the Mac to sleep")
        default: return nil
        }
    }

    private func holdToClose(_ progress: Double, area: CGRect) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(SeleneTheme.ink25, lineWidth: 4)
                Circle().trim(from: 0, to: progress).stroke(SeleneTheme.danger, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 28, height: 28)
            Text(L10n.format("Hold to close %@", [session.frontName])).font(.system(size: 17, weight: .semibold))
                .foregroundColor(SeleneTheme.ink)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(Capsule().fill(Color.black.opacity(0.75)))
        .position(x: area.midX, y: area.minY + 50)
    }

    private func toastView(_ text: String, area: CGRect) -> some View {
        Text(text).font(.system(size: 17, weight: .semibold)).foregroundColor(SeleneTheme.ink)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.75)))
            // Above the hints, clear of the Back hold's ring at the top.
            .position(x: area.midX, y: area.maxY - 120)
            .transition(.opacity)
    }

    // MARK: Hints

    private func hint(_ button: DesktopButton, _ label: String, hold: String? = nil) -> HintItem {
        HintItem(button.prompt(nintendo: nintendo), label, hold: hold)
    }

    private var hints: [HintItem] {
        switch session.layer {
        case .keyboard:
            return [hint(.confirm, L10n.text("Type")), hint(.cancel, L10n.text("Delete")),
                    hint(.context, L10n.text("Space")), hint(.rt, L10n.text("Enter")),
                    hint(.back, L10n.text("Close"))]
        case .toolMenu, .editMenu, .quickMenu:
            return [hint(.confirm, L10n.text("Choose")), hint(.cancel, L10n.text("Back"))]
        case .search:
            return [hint(.confirm, L10n.text("Choose")), hint(.cancel, L10n.text("Delete")),
                    hint(.rt, L10n.text("Run")), hint(.back, L10n.text("Close"))]
        case .picker:
            return [hint(.confirm, L10n.text("Open beside")), hint(.lb, L10n.text("Letter")),
                    hint(.cancel, L10n.text("Back"))]
        case .app where session.dialog != nil:
            // A dialog's answers by its own buttons' names: Menu accepts, Back cancels.
            let dialog = session.dialog
            let select = session.pointerMode == .cursor || !session.isAppInFront
                ? hint(.confirm, L10n.text("Click")) : hint(.confirm, L10n.text("Select"))
            // Over SwiftDeck's own dialog there is no app to close.
            let close = session.isAppInFront ? L10n.text("Hold 3 s: close app") : nil
            return [select, hint(.menu, dialog?.confirmTitle ?? L10n.text("Accept")),
                    hint(.back, dialog?.cancelTitle ?? L10n.text("Cancel"), hold: close)]
        case .app, .passthrough:
            // L3 has no glyph of its own in the prompt set: it is named, the switch it makes shown.
            let stick = HintItem(nil, "L3 · " + session.pointerMode.toggled.title)
            if session.pointerMode == .cursor {
                return [hint(.confirm, L10n.text("Click")), hint(.lb, L10n.text("Click")),
                        hint(.rb, L10n.text("Right click")),
                        hint(.back, L10n.text("Back"), hold: L10n.text("Hold 3 s: close app")),
                        hint(.view, L10n.text("Keyboard")), hint(.menu, L10n.text("Tools")), stick]
            }
            return [hint(.confirm, L10n.text("Select")), hint(.context, L10n.text("Options")),
                    hint(.back, L10n.text("Back"), hold: L10n.text("Hold 3 s: close app")),
                    hint(.view, L10n.text("Keyboard"), hold: L10n.text("Search in app")),
                    hint(.rt, L10n.text("Edit")), hint(.menu, L10n.text("Tools")), stick]
        }
    }

    static func symbol(for tool: DesktopTool) -> String {
        switch tool {
        case .keyboard: return "keyboard"
        case .search: return "magnifyingglass"
        case .edit: return "scissors"
        case .switchApp: return "square.stack.3d.up"
        case .pointerMode: return "cursorarrow.rays"
        case .hints: return "info.circle"
        case .split: return "rectangle.split.2x1"
        case .swapPane: return "arrow.left.arrow.right"
        case .swapSides: return "rectangle.2.swap"
        case .rotateSplit: return "rotate.right"
        case .unsplit: return "rectangle"
        case .home: return "house"
        case .closeApp: return "xmark.circle"
        }
    }

    static func symbol(for tool: EditTool) -> String {
        switch tool {
        case .copy: return "doc.on.doc"
        case .cut: return "scissors"
        case .paste: return "doc.on.clipboard"
        case .selectAll: return "selection.pin.in.out"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        }
    }
}

/// The Mac's volume over the quick menu; up and down change it.
private struct VolumeBar: View {
    let level: Float

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 24)
            ZStack(alignment: .leading) {
                Capsule().fill(SeleneTheme.ink25)
                Capsule().fill(SeleneTheme.ink).frame(width: 220 * CGFloat(level))
            }
            .frame(width: 220, height: 6)
            Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .semibold))
                .foregroundColor(SeleneTheme.ink60)
        }
        .foregroundColor(SeleneTheme.ink)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(Capsule().fill(Color.black.opacity(0.6)))
        .animation(SeleneTheme.quick, value: level)
    }
}

/// The focused control of an app, as a TV's focus: a bright rounded ring with a soft glow.
private struct FocusRingView: View {
    let frame: CGRect

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(SeleneTheme.focus, lineWidth: 3)
            .shadow(color: SeleneTheme.focusGlowStrong, radius: 10)
            .frame(width: frame.width + 10, height: frame.height + 10)
            .position(x: frame.midX, y: frame.midY)
    }
}

/// Black wedges over a pane's four corners, where a window's rounded corners would show what is behind it.
private struct SquareCorners: View {
    let rect: CGRect

    var body: some View {
        let r = DesktopLayout.cornerCover
        ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { corner in
                CornerWedge()
                    .fill(Color.black)
                    .frame(width: r, height: r)
                    .rotationEffect(.degrees(Double(corner) * 90))
                    .position(x: corner == 0 || corner == 3 ? rect.minX + r / 2 : rect.maxX - r / 2,
                              y: corner < 2 ? rect.minY + r / 2 : rect.maxY - r / 2)
            }
        }
    }

    /// The top-left corner outside a quarter circle; turned for the other corners.
    private struct CornerWedge: Shape {
        func path(in rect: CGRect) -> Path {
            let r = rect.width
            let k: CGFloat = 0.5523
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: r, y: 0))
            path.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: r * (1 - k), y: 0),
                          control2: CGPoint(x: 0, y: r * (1 - k)))
            path.closeSubpath()
            return path
        }
    }
}
