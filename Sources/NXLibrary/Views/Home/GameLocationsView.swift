import AppKit
import NXLibraryCore
import SwiftUI
import UniformTypeIdentifiers

extension Notification.Name {
    static let nxGameLocationsGamepadAction = Notification.Name("NXGameLocationsGamepadAction")
}

/// Where SwiftDeck looks for games (the Games row's last tile, and Settings → TV mode): the library's folder,
/// where new builds are installed, then the folders and apps added here. nxnative builds found there join the
/// library; any other app there shows in Games as a game of the Mac. Up and down move, A adds (or changes the
/// library's folder), Context removes, B goes back. The Finder's picker that A opens is answered with Menu
/// (choose) and Back (cancel), as every dialog in TV mode.
struct GameLocationsView: View {
    @ObservedObject var router: AppRouter
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject var macApps: MacAppCatalogModel

    @Environment(\.seleneCanvas) private var canvas
    @Environment(\.seleneBackdropStyle) private var backdropStyle
    @State private var focus = 0
    @State private var message: String?
    @State private var keys = TVKeyMonitor()

    enum Row: Equatable {
        case add
        case library
        case location(String)
    }

    private var rows: [Row] { [.add, .library] + settings.settings.tvGameLocations.map(Row.location) }

    private static let visibleRows = 6

    var body: some View {
        let rows = self.rows
        let selected = min(focus, rows.count - 1)
        let first = min(max(0, selected - 2), max(0, rows.count - Self.visibleRows))
        ZStack(alignment: .topLeading) {
            Color.clear.preference(key: SeleneBackdropRequestKey.self, value: SeleneBackdropRequest(style: backdropStyle))
            VStack(alignment: .leading, spacing: canvas.u(14)) {
                Text(L10n.text("Game locations")).seleneFont(52, .bold).foregroundColor(SeleneTheme.ink)
                Text(L10n.text("SwiftDeck looks for games in these folders and apps. nxnative builds join the library; any other app found here shows in Games."))
                    .seleneFont(20).foregroundColor(SeleneTheme.ink75)
                    .frame(width: canvas.u(1300), alignment: .leading)
                if let message {
                    Text(message).seleneFont(18, .semibold).foregroundColor(SeleneTheme.focus)
                }
                VStack(alignment: .leading, spacing: canvas.u(12)) {
                    ForEach(Array(rows.enumerated().dropFirst(first).prefix(Self.visibleRows)), id: \.offset) { index, row in
                        rowView(row, selected: index == selected)
                    }
                }
                .padding(.top, canvas.u(20))
            }
            .padding(.leading, canvas.u(80))
            .padding(.top, canvas.u(70))
            VStack {
                Spacer()
                SeleneHintsBar(left: hints(rows[selected]), right: [])
            }
            .frame(width: canvas.size.width, height: canvas.size.height)
        }
        .frame(width: canvas.size.width, height: canvas.size.height, alignment: .topLeading)
        .clipped()
        .animation(SeleneTheme.quick, value: focus)
        .onAppear {
            keys.install(route: .gameLocations, router: router, viewModel: viewModel) { handle($0) }
        }
        .onDisappear { keys.remove() }
        .onReceive(NotificationCenter.default.publisher(for: .nxGameLocationsGamepadAction)) { note in
            if let action = note.object as? GamepadAction { handle(action) }
        }
    }

    // MARK: Rows

    private func rowView(_ row: Row, selected: Bool) -> some View {
        HStack(spacing: canvas.u(24)) {
            picture(row)
                .frame(width: canvas.u(64), height: canvas.u(64))
            VStack(alignment: .leading, spacing: canvas.u(4)) {
                Text(title(row)).seleneFont(24, .semibold).foregroundColor(SeleneTheme.ink).lineLimit(1)
                if let detail = detail(row) {
                    Text(detail).seleneFont(16).foregroundColor(SeleneTheme.ink60).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
            if let count = gameCount(row) {
                Text(L10n.format("Games: %lld", [Int64(count)])).seleneFont(18).foregroundColor(SeleneTheme.ink75)
            }
        }
        .padding(.horizontal, canvas.u(26))
        .frame(width: canvas.u(1300), height: canvas.u(100))
        .background(RoundedRectangle(cornerRadius: canvas.u(18), style: .continuous)
            .fill(selected ? SeleneTheme.glass : SeleneTheme.glass.opacity(0.45)))
        .overlay(SeleneTileRing(cornerRadius: canvas.u(20), active: selected))
        .scaleEffect(selected ? 1.02 : 1, anchor: .leading)
    }

    @ViewBuilder
    private func picture(_ row: Row) -> some View {
        switch row {
        case .add:
            Image(systemName: "plus.circle.fill").font(.system(size: canvas.u(40))).foregroundColor(SeleneTheme.focus)
        case .library:
            Image(systemName: "books.vertical.fill").font(.system(size: canvas.u(36))).foregroundColor(SeleneTheme.ink)
        case .location(let path):
            if GameLocations.kind(of: path) == .app {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().interpolation(.high)
            } else {
                Image(systemName: "folder.fill").font(.system(size: canvas.u(36))).foregroundColor(SeleneTheme.ink)
            }
        }
    }

    private func title(_ row: Row) -> String {
        switch row {
        case .add: return L10n.text("Add a folder or a game")
        case .library: return L10n.text("Library folder")
        case .location(let path):
            let url = URL(fileURLWithPath: path)
            return GameLocations.kind(of: path) == .app ? url.deletingPathExtension().lastPathComponent : url.lastPathComponent
        }
    }

    private func detail(_ row: Row) -> String? {
        switch row {
        case .add: return L10n.text("Opens the Finder: choose folders to search, or game apps")
        case .library: return Self.abbreviated(viewModel.gameAppsFolder.path)
        case .location(let path):
            let exists = FileManager.default.fileExists(atPath: path)
            return exists ? Self.abbreviated(path) : L10n.format("Not found: %@", [Self.abbreviated(path)])
        }
    }

    /// The games found under a location, the library's and the Mac's.
    private func gameCount(_ row: Row) -> Int? {
        let root: String
        switch row {
        case .add: return nil
        case .library: root = viewModel.gameAppsFolder.standardizedFileURL.path
        case .location(let path): root = path
        }
        let inside = { (url: URL) in url.standardizedFileURL.path == root || url.standardizedFileURL.path.hasPrefix(root + "/") }
        return viewModel.libraryGames.filter { inside($0.url) }.count
            + macApps.apps.filter { $0.isGame && inside($0.url) }.count
    }

    private static func abbreviated(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }

    private func hints(_ row: Row) -> [HintItem] {
        let context: PromptButton = GameControllerService.shared.activeBrand == .nintendoSwitch ? .y : .x
        var items: [HintItem]
        switch row {
        case .add: items = [HintItem(.a, L10n.text("Add"))]
        case .library: items = [HintItem(.a, L10n.text("Change"))]
        case .location: items = [HintItem(context, L10n.text("Remove"))]
        }
        items.append(HintItem(.b, L10n.text("Back")))
        return items
    }

    // MARK: Input

    private func handle(_ action: GamepadAction) {
        let controller = GameControllerService.shared
        let rows = self.rows
        let selected = min(focus, rows.count - 1)
        switch action {
        case .navigateUp, .navigateDown:
            let next = min(max(selected + (action == .navigateUp ? -1 : 1), 0), rows.count - 1)
            guard next != selected else { return }
            focus = next
            SoundEffectService.shared.play(.focus)
        case .confirm:
            SoundEffectService.shared.play(.click)
            switch rows[selected] {
            case .add: add()
            case .library:
                viewModel.selectLibraryFolder()
                macApps.refresh(excluding: viewModel.gameBundleIDs)
            case .location: break
            }
        case _ where controller.isContext(action):
            guard case .location(let path) = rows[selected] else { return }
            SoundEffectService.shared.play(.back)
            apply(GameLocations.removing(path, from: settings.settings.tvGameLocations))
            focus = min(selected, self.rows.count - 1)
            message = L10n.format("%@ removed. Its games leave SwiftDeck; nothing is deleted.", [title(rows[selected])])
        case .cancel:
            leave()
        case _ where controller.isBack(action):
            leave()
        default:
            break
        }
    }

    /// The Finder's picker: folders and apps, several at once. In TV mode the controller drives it (Menu chooses,
    /// Back cancels).
    private func add() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application, .folder]
        panel.prompt = L10n.text("Add")
        panel.message = L10n.text("Choose folders where your games are, or game apps.")
        guard panel.runModal() == .OK else { return }
        let added = GameLocations.adding(panel.urls.map(\.path), to: settings.settings.tvGameLocations)
        let new = added.list.count - settings.settings.tvGameLocations.count
        apply(added.list)
        if !added.rejected.isEmpty {
            message = L10n.text("A whole disk is too big to search: choose the folder your games are in.")
        } else {
            message = new > 0 ? L10n.text("Added. Searching for games…") : L10n.text("Already in the list.")
            if new > 0 { focus = rows.count - 1 }
        }
    }

    /// The list saved, then both searches again: the library's (nxnative builds) and the Mac's games.
    private func apply(_ list: [String]) {
        settings.settings.tvGameLocations = list
        viewModel.loadLibrary()
        macApps.refresh(excluding: viewModel.gameBundleIDs)
    }

    private func leave() {
        SoundEffectService.shared.play(.back)
        router.back()
        if router.route == .gameLocations { router.showTVHome() }
    }
}
