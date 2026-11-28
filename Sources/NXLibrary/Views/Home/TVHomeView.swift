import AppKit
import ArcanePorting
import NXLibraryCore
import SwiftUI

extension Notification.Name {
    static let nxTVHomeGamepadAction = Notification.Name("NXTVHomeGamepadAction")
    static let nxAppLauncherGamepadAction = Notification.Name("NXAppLauncherGamepadAction")
    static let nxAppDetailGamepadAction = Notification.Name("NXAppDetailGamepadAction")
}

/// TV mode's home, as Google TV's: Recents (games and apps, newest first), Games (ending with the whole
/// library) and Apps (the pinned ones, ending with All apps). The focused row rides up to a fixed line; each row
/// keeps its own column (`TVHomeState`). Context opens a tile's options.
struct TVHomeView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var router: AppRouter
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var playSessions: PlaySessionStore
    @ObservedObject var runningGames: RunningGameMonitor
    let artwork: ArtworkStore
    @ObservedObject var macApps: MacAppCatalogModel
    @ObservedObject var desktop: DesktopSession

    @Environment(\.seleneCanvas) private var canvas
    @Environment(\.seleneBackdropStyle) private var backdropStyle
    @State private var state = TVHomeState()
    @State private var options: TileOptions?
    @State private var keys = TVKeyMonitor()
    /// Read again whenever SwiftDeck comes back (from System Settings, after allowing it).
    @State private var accessGranted = AccessibilityAccess.isGranted

    static let tile: CGFloat = 200
    static let pitch: CGFloat = 228
    static let rowHeight: CGFloat = 330
    static let firstRowTop: CGFloat = 330

    // MARK: Model

    private var games: [CatalogGame] {
        LibraryQuery(filter: .all).applyCatalog(to: viewModel.visibleCatalogGames, history: playSessions)
    }

    private var rows: [TVHomeRow] {
        let games = self.games
        let recentGames = games.compactMap { game in playSessions.lastPlayed(for: game.id).map { (game.id, $0) } }
        let recentApps = macApps.recents.apps.filter { macApps.byID[$0.bundleID] != nil }.map { ($0.bundleID, $0.opened) }
        let pinned = settings.settings.tvPinnedApps.filter { macApps.byID[$0] != nil || macApps.apps.isEmpty }
        return TVHome.rows(recents: TVHome.recents(games: recentGames, apps: recentApps), games: games.map(\.id),
                           macGames: macGames, pinnedApps: pinned, needsAccess: !accessGranted)
    }

    /// The Mac's own games (outside Steam and the library), the most recently opened first, then by name.
    private var macGames: [String] {
        TVHome.macGames(macApps.apps, opened: Dictionary(macApps.recents.apps.map { ($0.bundleID, $0.opened) },
                                                          uniquingKeysWith: { first, _ in first }))
    }

    private func catalogGame(_ id: UUID) -> CatalogGame? { viewModel.visibleCatalogGames.first { $0.id == id } }
    private func portedGame(_ id: UUID) -> PortedGame? { viewModel.libraryGames.first { $0.id == id } }

    private func title(of tile: TVHomeTile) -> String {
        switch tile {
        case .game(let id): return catalogGame(id)?.name ?? ""
        case .app(let bundleID): return macApps.byID[bundleID]?.name ?? bundleID
        case .library: return L10n.text("Library")
        case .gameLocations: return L10n.text("Add games")
        case .allApps: return L10n.text("All apps")
        case .allowAccess: return L10n.text("Allow Accessibility")
        }
    }

    private func isRunning(_ tile: TVHomeTile) -> Bool {
        switch tile {
        case .game(let id): return runningGames.runningGameIDs.contains(id)
        case .app(let bundleID): return macApps.running.contains(bundleID)
        default: return false
        }
    }

    private func rowTitle(_ kind: TVHomeRowKind) -> String {
        switch kind {
        case .setup: return L10n.text("Get started")
        case .recents: return L10n.text("Recents")
        case .games: return L10n.text("Games")
        case .apps: return L10n.text("Apps")
        }
    }

    // MARK: View

    var body: some View {
        let rows = self.rows
        let selected = state.selectedTile(in: rows)
        let focusedIndex = rows.firstIndex { $0.kind == state.row } ?? 0
        ZStack(alignment: .topLeading) {
            Color.clear.preference(key: SeleneBackdropRequestKey.self, value: SeleneBackdropRequest(style: backdropStyle))
            header(selected)
            ForEach(Array(rows.enumerated()), id: \.element.kind) { index, row in
                rowView(row, focused: index == focusedIndex)
                    .offset(y: canvas.u(Self.firstRowTop + CGFloat(index - focusedIndex) * Self.rowHeight))
                    .opacity(index < focusedIndex ? 0 : 1)
            }
            .animation(SeleneTheme.standard, value: focusedIndex)
            VStack {
                Spacer()
                SeleneHintsBar(left: hints(selected), right: [])
            }
            .frame(width: canvas.size.width, height: canvas.size.height)
            if let options {
                TileOptionsView(options: options)
                    .frame(width: canvas.size.width, height: canvas.size.height)
                    .transition(.opacity)
            }
        }
        .frame(width: canvas.size.width, height: canvas.size.height, alignment: .topLeading)
        .clipped()
        .animation(SeleneTheme.quick, value: options)
        .onAppear {
            state.reconcile(with: rows)
            keys.install(route: .home, router: router, viewModel: viewModel) { handle($0) }
        }
        .onDisappear { keys.remove() }
        .onChange(of: rows) { _, rows in state.reconcile(with: rows) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            accessGranted = AccessibilityAccess.isGranted
            desktop.refreshAccess()
        }
        .onReceive(NotificationCenter.default.publisher(for: .nxTVHomeGamepadAction)) { note in
            if let action = note.object as? GamepadAction { handle(action) }
        }
    }

    private func header(_ selected: TVHomeTile?) -> some View {
        VStack(alignment: .leading, spacing: canvas.u(10)) {
            HStack {
                Text(AppIdentity.name).seleneFont(30, .semibold).foregroundColor(SeleneTheme.ink)
                Spacer()
                ControllerBatteryView(size: canvas.u(22))
                    .padding(.trailing, canvas.u(18))
                if settings.settings.showClock {
                    TimelineView(.everyMinute) { context in
                        Text(context.date, format: .dateTime.hour().minute()).seleneFont(30, .semibold)
                            .foregroundColor(SeleneTheme.ink)
                    }
                }
            }
            Spacer().frame(height: canvas.u(40))
            Text(selected.map(title) ?? "").seleneFont(56, .bold).foregroundColor(SeleneTheme.ink).lineLimit(1)
            Text(selected.map(subtitle) ?? "").seleneFont(22).foregroundColor(SeleneTheme.ink75).lineLimit(2)
                .frame(maxWidth: canvas.u(1200), alignment: .leading)
        }
        .padding(.horizontal, canvas.u(80))
        .padding(.top, canvas.u(48))
        .frame(width: canvas.size.width, alignment: .leading)
        .animation(nil, value: selected)
    }

    private func subtitle(of tile: TVHomeTile) -> String {
        switch tile {
        case .game(let id):
            if isRunning(tile) { return L10n.text("Running") }
            if let date = playSessions.lastPlayed(for: id) {
                return L10n.format("Played %@", [date.formatted(.relative(presentation: .named))])
            }
            return L10n.text("Game")
        case .app(let bundleID):
            if isRunning(tile) { return L10n.text("Running") }
            return macApps.byID[bundleID]?.isGame == true ? L10n.text("Game for Mac") : L10n.text("App")
        case .library: return L10n.text("Every game, in Spotlight")
        case .gameLocations: return L10n.text("Folders and apps where games are found")
        case .allApps: return L10n.format("%lld apps on this Mac", [Int64(macApps.apps.count)])
        case .allowAccess:
            return L10n.text("SwiftDeck needs it to place, click and type in your apps. Turn on SwiftDeck in the list.")
        }
    }

    private func rowView(_ row: TVHomeRow, focused: Bool) -> some View {
        let column = state.column(in: row.kind)
        let scroll = CGFloat(max(0, column - 5)) * Self.pitch
        return VStack(alignment: .leading, spacing: canvas.u(18)) {
            Text(rowTitle(row.kind)).seleneFont(24, .semibold)
                .foregroundColor(focused ? SeleneTheme.ink : SeleneTheme.ink60)
            ZStack(alignment: .topLeading) {
                ForEach(Array(row.tiles.enumerated()), id: \.element.key) { index, tile in
                    tileView(tile, selected: focused && index == column)
                        .offset(x: canvas.u(CGFloat(index) * Self.pitch - scroll))
                        .onTapGesture {
                            state.select(row: row.kind, column: index)
                            activate(tile)
                        }
                }
            }
            .animation(SeleneTheme.standard, value: column)
        }
        .padding(.leading, canvas.u(80))
    }

    private func tileView(_ tile: TVHomeTile, selected: Bool) -> some View {
        let side = canvas.u(Self.tile)
        let shape = RoundedRectangle(cornerRadius: canvas.u(16), style: .continuous)
        return VStack(spacing: canvas.u(10)) {
            ZStack {
                shape.fill(SeleneTheme.glass)
                tileFace(tile, side: side).clipShape(shape)
                SeleneTileRing(cornerRadius: canvas.u(18), active: selected)
                    .frame(width: side + canvas.u(14), height: side + canvas.u(14))
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.45), radius: canvas.u(10))
            HStack(spacing: canvas.u(6)) {
                if isRunning(tile) { Circle().fill(SeleneTheme.success).frame(width: canvas.u(8), height: canvas.u(8)) }
                if case .app = tile {
                    Text(title(of: tile)).seleneFont(17).foregroundColor(SeleneTheme.ink82).lineLimit(1)
                }
            }
            .frame(width: side, height: canvas.u(22))
        }
        .scaleEffect(selected ? 1.08 : 1, anchor: .top)
        .animation(SeleneTheme.quick, value: selected)
    }

    @ViewBuilder
    private func tileFace(_ tile: TVHomeTile, side: CGFloat) -> some View {
        switch tile {
        case .game(let id):
            if let game = portedGame(id) {
                SpotlightTileArtwork(game: game, side: side, artwork: artwork, ownIconFirst: true)
            } else if let game = catalogGame(id) {
                CatalogNativeArtwork(game: game, role: .square, look: PortingTileLook.make(catalog: game))
            }
        case .app(let bundleID):
            if let app = macApps.byID[bundleID] {
                Image(nsImage: macApps.icon(for: app)).resizable().interpolation(.high)
                    .frame(width: side * 0.62, height: side * 0.62)
            } else {
                MaterialIconView(.platform, size: 64).foregroundColor(SeleneTheme.ink60)
            }
        case .library:
            MaterialIconView(.collections, size: 64).foregroundColor(SeleneTheme.ink)
        case .gameLocations:
            Image(systemName: "plus.rectangle.on.folder.fill").font(.system(size: side * 0.28))
                .foregroundColor(SeleneTheme.ink)
        case .allApps:
            Image(systemName: "square.grid.3x3.fill").font(.system(size: side * 0.3)).foregroundColor(SeleneTheme.ink)
        case .allowAccess:
            Image(systemName: "hand.raised.fill").font(.system(size: side * 0.3)).foregroundColor(SeleneTheme.untested)
        }
    }

    private func hints(_ selected: TVHomeTile?) -> [HintItem] {
        var items = [HintItem(.a, L10n.text("Open"), action: { if let selected { activate(selected) } })]
        if case .game = selected { items.append(HintItem(context, L10n.text("Options"))) }
        if case .app = selected { items.append(HintItem(context, L10n.text("Options"))) }
        items.append(HintItem(.view, L10n.text("All apps"), action: { router.openApps() }))
        items.append(HintItem(.menu, L10n.text("Menu"), glyph: .menu, action: { router.isMenuPresented = true }))
        return items
    }

    private var context: PromptButton {
        GameControllerService.shared.activeBrand == .nintendoSwitch ? .y : .x
    }

    // MARK: Input

    private func handle(_ action: GamepadAction) {
        if let current = options {
            options = current.handle(action, controller: GameControllerService.shared)
            return
        }
        let rows = self.rows
        let controller = GameControllerService.shared
        switch action {
        case .navigateUp, .tabPrevious: move(.up, rows)
        case .navigateDown, .tabNext: move(.down, rows)
        case .navigateLeft: move(.left, rows)
        case .navigateRight: move(.right, rows)
        case .confirm:
            if let tile = state.selectedTile(in: rows) { activate(tile) }
        case .view: router.openApps()
        case _ where controller.isContext(action):
            if let tile = state.selectedTile(in: rows) { openOptions(tile) }
        default: break
        }
    }

    private func move(_ direction: MoveDirection, _ rows: [TVHomeRow]) {
        if state.move(direction, in: rows) { SoundEffectService.shared.play(.focus) }
    }

    private func activate(_ tile: TVHomeTile) {
        SoundEffectService.shared.play(.click)
        switch tile {
        case .game(let id): showInLibrary(id)
        case .app(let bundleID):
            if macApps.byID[bundleID] != nil { router.showAppDetail(bundleID) }
        case .library: router.showLibrary()
        case .gameLocations: router.openGameLocations()
        case .allApps: router.openApps()
        case .allowAccess:
            AccessibilityAccess.request()
            AccessibilityAccess.openSettings()
        }
    }

    /// Play as Spotlight's pill does; a game that is not ready to play opens on its Spotlight page instead.
    private func play(_ id: UUID) {
        if let game = portedGame(id) {
            let step = GamePrimaryStep.decide(unavailable: GameResourceState.unavailableReason(for: game) != nil,
                                              playable: game.isPlayableLocally,
                                              sourcesAvailable: GameResourceState.sourcesAvailable(for: game))
            if step == .play { return viewModel.launchGame(game) }
        } else if let game = catalogGame(id), game.integration == .steam, SteamPlayCoordinator.shared.canPlay(game) {
            return SteamPlayCoordinator.shared.play(game)
        }
        showInLibrary(id)
    }

    private func showInLibrary(_ id: UUID) {
        router.showLibrary()
        router.requestSpotlightSelect(id)
    }

    private func openOptions(_ tile: TVHomeTile) {
        var actions: [TileOptions.Action] = []
        switch tile {
        case .game(let id):
            actions.append(.init(title: L10n.text("Play")) { play(id) })
            if let game = portedGame(id), runningGames.isRunning(game) {
                actions.append(.init(title: L10n.text("Close game")) { viewModel.askCloseGame(game) })
            }
            actions.append(.init(title: L10n.text("Show in library")) { showInLibrary(id) })
            if let game = portedGame(id) {
                actions.append(.init(title: L10n.text("Game options")) { viewModel.openGameOptions(game, from: .spotlight) })
            }
        case .app(let bundleID):
            if let app = macApps.byID[bundleID] {
                actions.append(.init(title: macApps.running.contains(bundleID) ? L10n.text("Return to app") : L10n.text("Open")) {
                    macApps.running.contains(bundleID) ? desktop.activate(bundleID: bundleID) : desktop.open(app)
                })
            }
            if macApps.running.contains(bundleID) {
                actions.append(.init(title: L10n.text("Close app")) { desktop.quit(bundleID: bundleID) })
            }
            let pinned = settings.settings.tvPinnedApps.contains(bundleID)
            actions.append(.init(title: pinned ? L10n.text("Remove from Apps") : L10n.text("Add to Apps")) {
                togglePin(bundleID)
            })
            if state.row == .recents {
                actions.append(.init(title: L10n.text("Remove from Recents")) { macApps.forget(bundleID) })
            }
            if pinned, state.row == .apps {
                // The Apps row follows the order of the pins; the focus moves with the app.
                for (title, delta) in [(L10n.text("Move left"), -1), (L10n.text("Move right"), 1)] {
                    actions.append(.init(title: title) { movePin(bundleID, by: delta) })
                }
            }
        case .library, .gameLocations, .allApps, .allowAccess:
            return
        }
        options = TileOptions(title: title(of: tile), actions: actions)
        SoundEffectService.shared.play(.openPanel)
    }

    private func movePin(_ bundleID: String, by delta: Int) {
        let moved = TVHome.moving(bundleID, by: delta, in: settings.settings.tvPinnedApps)
        settings.settings.tvPinnedApps = moved
        if let column = moved.firstIndex(of: bundleID) { state.select(row: .apps, column: column) }
    }

    private func togglePin(_ bundleID: String) {
        var pinned = settings.settings.tvPinnedApps
        if let index = pinned.firstIndex(of: bundleID) { pinned.remove(at: index) } else { pinned.append(bundleID) }
        settings.settings.tvPinnedApps = pinned
    }
}

/// A tile's options (Context): a short list over the home, A runs one, B or Back closes it.
struct TileOptions: Equatable {
    struct Action {
        let title: String
        let run: () -> Void
    }

    let title: String
    let actions: [Action]
    var index = 0

    static func == (lhs: TileOptions, rhs: TileOptions) -> Bool {
        lhs.title == rhs.title && lhs.index == rhs.index && lhs.actions.map(\.title) == rhs.actions.map(\.title)
    }

    /// The options after an input; nil once they close.
    @MainActor
    func handle(_ action: GamepadAction, controller: GameControllerService) -> TileOptions? {
        var next = self
        switch action {
        case .navigateUp: next.index = max(0, index - 1)
        case .navigateDown: next.index = min(actions.count - 1, index + 1)
        case .confirm:
            actions[index].run()
            return nil
        case .cancel: return nil
        case _ where controller.isBack(action) || controller.isContext(action): return nil
        default: break
        }
        return next
    }
}

private struct TileOptionsView: View {
    let options: TileOptions
    @Environment(\.seleneCanvas) private var canvas

    var body: some View {
        ZStack {
            SeleneTheme.scrim65
            VStack(alignment: .leading, spacing: canvas.u(8)) {
                Text(options.title).seleneFont(26, .semibold).foregroundColor(SeleneTheme.ink)
                    .padding(.bottom, canvas.u(8))
                ForEach(Array(options.actions.enumerated()), id: \.offset) { index, action in
                    Text(action.title).seleneFont(22, .medium)
                        .foregroundColor(index == options.index ? SeleneTheme.onFocus : SeleneTheme.ink)
                        .padding(.horizontal, canvas.u(18))
                        .frame(width: canvas.u(460), height: canvas.u(56), alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: canvas.u(12), style: .continuous)
                            .fill(index == options.index ? SeleneTheme.focus : SeleneTheme.ink.opacity(0.06)))
                }
            }
            .padding(canvas.u(28))
            .background(RoundedRectangle(cornerRadius: canvas.u(20), style: .continuous).fill(SeleneTheme.glassCard))
        }
    }
}
