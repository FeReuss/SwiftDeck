import AppKit
import Combine
import NXLibraryCore

/// TV mode's list of the Mac's apps: found by `MacAppScanner` off the main thread, with their icons, which are
/// running, and the recents. The home's Apps and Recents rows and the launcher read it.
@MainActor
final class MacAppCatalogModel: ObservableObject {
    @Published private(set) var apps: [MacApp] = []
    @Published private(set) var isScanning = false
    /// Bundle IDs of the apps running now.
    @Published private(set) var running: Set<String> = []
    @Published private(set) var recents = DesktopRecents()

    private(set) var byID: [String: MacApp] = [:]
    /// The game locations (Settings → TV mode): every app found there is a game.
    var gameLocations: () -> [String] = { [] }
    private let recentsStore = DesktopRecentsStore()
    private var icons: [String: NSImage] = [:]
    private var observers: [NSObjectProtocol] = []
    private var generation = 0

    init() {
        recents = recentsStore.recents
        refreshRunning()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunning() }
            })
        }
    }

    /// Scans again; `excluding` drops Arcane and the library's own game apps (they are games, not apps). The
    /// game locations add their apps as games.
    func refresh(excluding: Set<String>) {
        generation += 1
        let ticket = generation
        isScanning = true
        var excluded = excluding
        if let own = Bundle.main.bundleIdentifier { excluded.insert(own) }
        let locations = GameLocations.split(gameLocations())
        DispatchQueue.global(qos: .userInitiated).async { [weak self, excluded] in
            let apps = MacAppScanner().scan(roots: MacAppScanner.standardRoots(), extras: MacAppScanner.standardExtras,
                                            excluding: excluded)
            // Game folders are searched a level deeper (a store's `common/<Game>/<Game>.app`).
            let games = MacAppScanner(maxDepth: 3).scan(roots: locations.folders, extras: locations.apps,
                                                        excluding: excluded, games: true)
            let found = MacAppScanner.merged(apps, games: games)
            Task { @MainActor [weak self] in
                guard let self, self.generation == ticket else { return }
                self.apps = found
                self.byID = Dictionary(found.map { ($0.bundleID, $0) }, uniquingKeysWith: { first, _ in first })
                self.isScanning = false
            }
        }
    }

    func icon(for app: MacApp) -> NSImage {
        if let cached = icons[app.bundleID] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: app.url.path)
        icons[app.bundleID] = icon
        return icon
    }

    /// An uninstalled app leaves Recents.
    func forget(_ bundleID: String) {
        recentsStore.forget(bundleID)
        recents = recentsStore.recents
    }

    func noteOpened(_ bundleID: String) {
        recentsStore.note(bundleID)
        recents = recentsStore.recents
    }

    private func refreshRunning() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
}
