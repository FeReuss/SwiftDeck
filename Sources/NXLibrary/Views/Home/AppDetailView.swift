import AppKit
import NXLibraryCore
import SwiftUI

/// An app's page in TV mode, opened before the app itself as a game's page is: its icon and name, who made it,
/// version, size, when it was last opened, the Mac App Store's description and screenshots when the store has
/// it, and Open, pin on the home and uninstall. Left and right move between the buttons, A presses, B goes back.
struct AppDetailView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var macApps: MacAppCatalogModel
    @ObservedObject var desktop: DesktopSession
    @StateObject private var model: AppDetailModel

    @Environment(\.seleneCanvas) private var canvas
    @Environment(\.seleneBackdropStyle) private var backdropStyle
    @Environment(\.locale) private var locale
    @State private var focus = 0
    @State private var confirmingUninstall = false
    @State private var message: String?
    @State private var keys = TVKeyMonitor()

    enum Action: Equatable { case open, pin, uninstall }

    init(app: MacApp, router: AppRouter, viewModel: AppViewModel, settings: AppSettingsStore,
         macApps: MacAppCatalogModel, desktop: DesktopSession) {
        self.router = router
        self.viewModel = viewModel
        self.settings = settings
        self.macApps = macApps
        self.desktop = desktop
        _model = StateObject(wrappedValue: AppDetailModel(app: app))
    }

    private var app: MacApp { model.app }
    /// Its process is alive: it must be closed before it is uninstalled.
    private var isRunning: Bool { macApps.running.contains(app.bundleID) }
    /// Open on the home's terms (a window to return to): Return to app.
    private var isOpen: Bool { macApps.open.contains(app.bundleID) }
    private var isPinned: Bool { settings.settings.tvPinnedApps.contains(app.bundleID) }

    private var actions: [Action] {
        AppFacts.canUninstall(app.url) ? [.open, .pin, .uninstall] : [.open, .pin]
    }

    private func title(_ action: Action) -> String {
        switch action {
        case .open: return isOpen ? L10n.text("Return to app") : L10n.text("Open")
        case .pin: return isPinned ? L10n.text("Remove from Apps") : L10n.text("Add to Apps")
        case .uninstall: return L10n.text("Uninstall")
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.preference(key: SeleneBackdropRequestKey.self, value: SeleneBackdropRequest(style: backdropStyle))
            VStack(alignment: .leading, spacing: canvas.u(34)) {
                header
                buttons
                if let text = model.listing?.description {
                    Text(text).seleneFont(20).foregroundColor(SeleneTheme.ink82)
                        .lineLimit(6).frame(width: canvas.u(1200), alignment: .leading)
                }
                if !model.screenshots.isEmpty {
                    HStack(spacing: canvas.u(18)) {
                        ForEach(Array(model.screenshots.enumerated()), id: \.offset) { _, image in
                            Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                                .frame(height: canvas.u(250))
                                .clipShape(RoundedRectangle(cornerRadius: canvas.u(12), style: .continuous))
                                .shadow(color: .black.opacity(0.4), radius: canvas.u(8))
                        }
                    }
                }
            }
            .padding(.leading, canvas.u(80))
            .padding(.top, canvas.u(70))
            VStack {
                Spacer()
                SeleneHintsBar(left: [HintItem(.a, L10n.text("Choose")), HintItem(.b, L10n.text("Back"))], right: [])
            }
            .frame(width: canvas.size.width, height: canvas.size.height)
            if confirmingUninstall { uninstallDialog }
        }
        .frame(width: canvas.size.width, height: canvas.size.height, alignment: .topLeading)
        .clipped()
        .animation(SeleneTheme.quick, value: confirmingUninstall)
        .task { await model.load(recent: macApps.recents.apps.first { $0.bundleID == app.bundleID }?.opened) }
        .onAppear {
            keys.install(route: .appDetail(app.bundleID), router: router, viewModel: viewModel) { handle($0) }
        }
        .onDisappear { keys.remove() }
        .onReceive(NotificationCenter.default.publisher(for: .nxAppDetailGamepadAction)) { note in
            if let action = note.object as? GamepadAction { handle(action) }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: canvas.u(40)) {
            ZStack {
                RoundedRectangle(cornerRadius: canvas.u(28), style: .continuous).fill(SeleneTheme.glass)
                Image(nsImage: macApps.icon(for: app)).resizable().interpolation(.high)
                    .frame(width: canvas.u(170), height: canvas.u(170))
            }
            .frame(width: canvas.u(240), height: canvas.u(240))
            .shadow(color: .black.opacity(0.45), radius: canvas.u(12))
            VStack(alignment: .leading, spacing: canvas.u(12)) {
                Text(app.name).seleneFont(56, .bold).foregroundColor(SeleneTheme.ink).lineLimit(1)
                if let developer = model.developer {
                    Text(developer).seleneFont(24).foregroundColor(SeleneTheme.ink75)
                }
                HStack(spacing: canvas.u(26)) {
                    fact(L10n.text("Version"), model.version)
                    fact(L10n.text("Size"), model.size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) })
                    fact(L10n.text("Last opened"), model.lastOpened.map {
                        $0.formatted(.relative(presentation: .named).locale(locale))
                    } ?? L10n.text("Never"))
                    fact(L10n.text("Category"), model.category ?? (app.isGame ? L10n.text("Game for Mac") : nil))
                    if let rating = model.listing?.rating {
                        fact(L10n.text("Rating"), String(format: "%.1f ★", rating))
                    }
                }
                if let message {
                    Text(message).seleneFont(18, .semibold).foregroundColor(SeleneTheme.danger)
                }
            }
        }
    }

    @ViewBuilder
    private func fact(_ label: String, _ value: String?) -> some View {
        if let value {
            VStack(alignment: .leading, spacing: canvas.u(4)) {
                Text(label).seleneFont(15).foregroundColor(SeleneTheme.ink60)
                Text(value).seleneFont(20, .semibold).foregroundColor(SeleneTheme.ink)
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: canvas.u(16)) {
            ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                let focused = index == focus
                Text(title(action)).seleneFont(22, .semibold)
                    .foregroundColor(focused ? SeleneTheme.onFocus : (action == .uninstall ? SeleneTheme.danger : SeleneTheme.ink))
                    .padding(.horizontal, canvas.u(30))
                    .frame(height: canvas.u(64))
                    .background(Capsule().fill(focused ? SeleneTheme.focus : SeleneTheme.glass))
                    .scaleEffect(focused ? 1.05 : 1)
                    .animation(SeleneTheme.quick, value: focused)
                    .onTapGesture {
                        focus = index
                        run(action)
                    }
            }
        }
    }

    private var uninstallDialog: some View {
        ZStack {
            SeleneTheme.scrim65
            VStack(spacing: canvas.u(18)) {
                Text(L10n.format("Move %@ to the Trash?", [app.name])).seleneFont(30, .semibold).foregroundColor(SeleneTheme.ink)
                Text(L10n.text("You can bring it back from the Trash until you empty it. Its settings and documents stay on the Mac."))
                    .seleneFont(19).foregroundColor(SeleneTheme.ink75).multilineTextAlignment(.center)
                    .frame(width: canvas.u(760))
                SeleneHintsBar(left: [HintItem(.a, L10n.text("Move to Trash")), HintItem(.b, L10n.text("Cancel"))],
                               right: [], bottom: 0)
                    .frame(width: canvas.u(620))
            }
            .padding(canvas.u(40))
            .background(RoundedRectangle(cornerRadius: canvas.u(22), style: .continuous).fill(SeleneTheme.glassCard))
        }
        .transition(.opacity)
    }

    // MARK: Input

    private func handle(_ action: GamepadAction) {
        let controller = GameControllerService.shared
        if confirmingUninstall {
            switch action {
            case .confirm: uninstall()
            case .cancel: confirmingUninstall = false
            case _ where controller.isBack(action): confirmingUninstall = false
            default: break
            }
            return
        }
        switch action {
        case .navigateLeft: move(-1)
        case .navigateRight: move(1)
        case .confirm: run(actions[min(focus, actions.count - 1)])
        case .cancel: leave()
        case _ where controller.isBack(action): leave()
        case _ where controller.isContext(action): run(.pin)
        default: break
        }
    }

    private func move(_ delta: Int) {
        let next = min(max(focus + delta, 0), actions.count - 1)
        guard next != focus else { return }
        focus = next
        SoundEffectService.shared.play(.focus)
    }

    private func run(_ action: Action) {
        SoundEffectService.shared.play(.click)
        message = nil
        switch action {
        case .open:
            if isOpen { desktop.activate(bundleID: app.bundleID) } else { desktop.open(app) }
        case .pin:
            var pinned = settings.settings.tvPinnedApps
            if let index = pinned.firstIndex(of: app.bundleID) { pinned.remove(at: index) } else { pinned.append(app.bundleID) }
            settings.settings.tvPinnedApps = pinned
        case .uninstall:
            if isRunning {
                message = L10n.text("Close the app before uninstalling it.")
            } else {
                confirmingUninstall = true
            }
        }
    }

    /// To the Trash, from where the player can bring it back; the lists forget it at once.
    private func uninstall() {
        confirmingUninstall = false
        let bundleID = app.bundleID
        NSWorkspace.shared.recycle([app.url]) { _, error in
            Task { @MainActor in
                if let error {
                    message = L10n.format("%@ could not be moved to the Trash: %@", [app.name, error.localizedDescription])
                    SoundEffectService.shared.play(.error)
                    return
                }
                settings.settings.tvPinnedApps.removeAll { $0 == bundleID }
                macApps.forget(bundleID)
                macApps.refresh(excluding: viewModel.gameBundleIDs)
                leave()
            }
        }
    }

    private func leave() {
        router.back()
        if case .appDetail = router.route { router.showTVHome() }
    }
}
