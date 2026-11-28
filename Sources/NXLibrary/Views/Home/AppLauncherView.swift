import AppKit
import NXLibraryCore
import SwiftUI

/// All apps: every app of the Mac in a grid, filtered by a search typed with the on-screen keyboard (View).
/// Context pins or unpins an app on the home's Apps row. (A split's second app is chosen over the app itself:
/// `SplitPickerView`.)
struct AppLauncherView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var macApps: MacAppCatalogModel
    @ObservedObject var desktop: DesktopSession

    @Environment(\.seleneCanvas) private var canvas
    @Environment(\.seleneBackdropStyle) private var backdropStyle
    @State private var index = 0
    @State private var query = ""
    @State private var keyboard: OnScreenKeyboard?
    @State private var keys = TVKeyMonitor()

    static let columns = 7
    static let cell: CGFloat = 220

    private var apps: [MacApp] {
        let needle = query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard !needle.isEmpty else { return macApps.apps }
        return macApps.apps.filter {
            $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).contains(needle)
        }
    }

    var body: some View {
        let apps = self.apps
        let selected = apps.isEmpty ? nil : min(index, apps.count - 1)
        let line = (selected ?? 0) / Self.columns
        ZStack(alignment: .topLeading) {
            Color.clear.preference(key: SeleneBackdropRequestKey.self, value: SeleneBackdropRequest(style: backdropStyle))
            grid(apps, selected: selected)
                .offset(y: canvas.u(230 - CGFloat(max(0, line - 1)) * Self.cell))
                .animation(SeleneTheme.standard, value: line)
            // The title stays over the tiles that scroll up under it.
            LinearGradient(colors: [SeleneTheme.scrim, SeleneTheme.scrim.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(width: canvas.size.width, height: canvas.u(230))
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: canvas.u(8)) {
                Text(L10n.text("All apps"))
                    .seleneFont(44, .bold).foregroundColor(SeleneTheme.ink)
                HStack(spacing: canvas.u(10)) {
                    Image(systemName: "magnifyingglass").font(.system(size: canvas.u(22)))
                    Text(query.isEmpty ? L10n.text("Press View to search") : query).seleneFont(22)
                }
                .foregroundColor(query.isEmpty ? SeleneTheme.ink60 : SeleneTheme.ink)
            }
            .padding(.leading, canvas.u(80)).padding(.top, canvas.u(60))

            if macApps.isScanning && macApps.apps.isEmpty {
                ProgressView().controlSize(.large).frame(width: canvas.size.width, height: canvas.size.height)
            }
            if let keyboard {
                OnScreenKeyboardView(keyboard: keyboard)
                    .frame(width: canvas.u(1100))
                    .position(x: canvas.size.width / 2, y: canvas.size.height - canvas.u(250))
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            VStack {
                Spacer()
                SeleneHintsBar(left: hints(selected.map { apps[$0] }), right: [])
            }
            .frame(width: canvas.size.width, height: canvas.size.height)
        }
        .frame(width: canvas.size.width, height: canvas.size.height, alignment: .topLeading)
        .clipped()
        .animation(SeleneTheme.quick, value: keyboard != nil)
        .onAppear {
            if macApps.apps.isEmpty { macApps.refresh(excluding: viewModel.gameBundleIDs) }
            keys.install(route: .apps, router: router, viewModel: viewModel) { handle($0) }
        }
        .onDisappear { keys.remove() }
        .onReceive(NotificationCenter.default.publisher(for: .nxAppLauncherGamepadAction)) { note in
            if let action = note.object as? GamepadAction { handle(action) }
        }
    }

    private func grid(_ apps: [MacApp], selected: Int?) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(apps.enumerated()), id: \.element.bundleID) { position, app in
                cell(app, selected: position == selected)
                    .offset(x: canvas.u(80 + CGFloat(position % Self.columns) * Self.cell),
                            y: canvas.u(CGFloat(position / Self.columns) * Self.cell))
                    .onTapGesture {
                        index = position
                        open(app)
                    }
            }
        }
    }

    private func cell(_ app: MacApp, selected: Bool) -> some View {
        let side = canvas.u(150)
        let pinned = settings.settings.tvPinnedApps.contains(app.bundleID)
        return VStack(spacing: canvas.u(10)) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: canvas.u(18), style: .continuous).fill(SeleneTheme.glass)
                Image(nsImage: macApps.icon(for: app)).resizable().interpolation(.high)
                    .frame(width: side * 0.7, height: side * 0.7)
                    .frame(width: side, height: side)
                if pinned {
                    Image(systemName: "pin.fill").font(.system(size: canvas.u(16))).foregroundColor(SeleneTheme.focus)
                        .padding(canvas.u(10))
                }
                SeleneTileRing(cornerRadius: canvas.u(20), active: selected)
                    .frame(width: side + canvas.u(12), height: side + canvas.u(12))
                    .frame(width: side, height: side)
            }
            .frame(width: side, height: side)
            Text(app.name).seleneFont(17, selected ? .semibold : .regular)
                .foregroundColor(selected ? SeleneTheme.ink : SeleneTheme.ink75)
                .lineLimit(1)
                .frame(width: canvas.u(Self.cell - 20))
        }
        .scaleEffect(selected ? 1.08 : 1)
        .animation(SeleneTheme.quick, value: selected)
    }

    private func hints(_ app: MacApp?) -> [HintItem] {
        let context: PromptButton = GameControllerService.shared.activeBrand == .nintendoSwitch ? .y : .x
        if keyboard != nil {
            return [HintItem(.a, L10n.text("Type")), HintItem(.b, L10n.text("Delete")),
                    HintItem(.view, L10n.text("Done"))]
        }
        var items = [HintItem(.a, L10n.text("Open"))]
        if let app {
            let pinned = settings.settings.tvPinnedApps.contains(app.bundleID)
            items.append(HintItem(context, pinned ? L10n.text("Remove from Apps") : L10n.text("Add to Apps")))
        }
        items.append(HintItem(.lb, L10n.text("Letter")))
        items.append(HintItem(.view, L10n.text("Search")))
        items.append(HintItem(.b, L10n.text("Back")))
        return items
    }

    // MARK: Input

    private func handle(_ action: GamepadAction) {
        let controller = GameControllerService.shared
        if var typing = keyboard {
            switch action {
            case .navigateUp: typing.move(.up)
            case .navigateDown: typing.move(.down)
            case .navigateLeft: typing.move(.left)
            case .navigateRight: typing.move(.right)
            case .confirm:
                if typing.press().apply(to: &query) { keyboard = nil; return }
                if typing.focusedKey == .hide { keyboard = nil; return }
            case .cancel: KeyboardOutput.delete.apply(to: &query)
            case .view: keyboard = nil; return
            case _ where controller.isBack(action): keyboard = nil; return
            default: break
            }
            keyboard = typing
            index = 0
            return
        }
        let apps = self.apps
        switch action {
        case .navigateLeft: step(-1, count: apps.count)
        case .navigateRight: step(1, count: apps.count)
        case .navigateUp: step(-Self.columns, count: apps.count)
        case .navigateDown: step(Self.columns, count: apps.count)
        case .tabNext, .tabPrevious:
            guard !apps.isEmpty else { return }
            let target = LetterJump.target(in: apps.map(\.name), from: min(index, apps.count - 1),
                                           forward: action == .tabNext)
            step(target - min(index, apps.count - 1), count: apps.count)
        case .confirm:
            guard !apps.isEmpty else { return }
            open(apps[min(index, apps.count - 1)])
        case .view: keyboard = OnScreenKeyboard()
        case .cancel: leave()
        case _ where controller.isBack(action): leave()
        case _ where controller.isContext(action):
            guard !apps.isEmpty else { return }
            togglePin(apps[min(index, apps.count - 1)].bundleID)
        default: break
        }
    }

    private func step(_ delta: Int, count: Int) {
        guard count > 0 else { return }
        let next = min(max(index + delta, 0), count - 1)
        guard next != index else { return }
        index = next
        SoundEffectService.shared.play(.focus)
    }

    /// An app's page first, as on the home.
    private func open(_ app: MacApp) {
        SoundEffectService.shared.play(.click)
        router.showAppDetail(app.bundleID)
    }

    private func leave() {
        router.back()
        if router.route == .apps { router.showTVHome() }
    }

    private func togglePin(_ bundleID: String) {
        var pinned = settings.settings.tvPinnedApps
        if let index = pinned.firstIndex(of: bundleID) { pinned.remove(at: index) } else { pinned.append(bundleID) }
        settings.settings.tvPinnedApps = pinned
        SoundEffectService.shared.play(.click)
    }
}
