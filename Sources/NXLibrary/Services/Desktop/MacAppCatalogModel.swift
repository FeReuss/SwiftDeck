import AppKit
import Combine
import NXLibraryCore

/// TV mode's list of the Mac's apps: found by `MacAppScanner` off the main thread, with their icons, which are
/// running, and the recents. The home's Apps and Recents rows and the launcher read it.
@MainActor
final class MacAppCatalogModel: ObservableObject {
    @Published private(set) var apps: [MacApp] = []
    @Published private(set) var isScanning = false
    /// Bundle IDs of the apps whose process is alive (to close one, or before uninstalling it).
    @Published private(set) var running: Set<String> = []
    /// Bundle IDs of the apps the home shows as open (`OpenApps`): alive, with a window, not being closed.
    @Published private(set) var open: Set<String> = []
    @Published private(set) var recents = DesktopRecents()

    private(set) var byID: [String: MacApp] = [:]
    /// The game locations (Settings → TV mode): every app found there is a game.
    var gameLocations: () -> [String] = { [] }
    private let recentsStore = DesktopRecentsStore()
    private var icons: [String: NSImage] = [:]
    private var observers: [NSObjectProtocol] = []
    private var generation = 0
    /// Apps SwiftDeck asked to quit (or hid) and that have not quit or come back yet.
    private var closing: Set<String> = []

    init() {
        recents = recentsStore.recents
        refreshRunning()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                     NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                     NSWorkspace.didUnhideApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    // Quit, or back in front: either way it is no longer on its way out.
                    if name == NSWorkspace.didTerminateApplicationNotification || name == NSWorkspace.didActivateApplicationNotification,
                       let id = app?.bundleIdentifier, app?.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                        self?.closing.remove(id)
                    }
                    self?.refreshRunning()
                }
            })
        }
        // Windows close without a notification: they are counted again whenever SwiftDeck comes forward, and once
        // more a moment later for an app still closing its last window.
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshRunning()
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    self?.refreshRunning()
                }
            }
        })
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
        closing.remove(bundleID)
        recentsStore.note(bundleID)
        recents = recentsStore.recents
        refreshRunning()
    }

    /// SwiftDeck asked the app to quit (or hid Finder): the home shows it closed at once, though the process may
    /// take a while to end, or stay without windows.
    func noteClosing(_ bundleID: String) {
        closing.insert(bundleID)
        refreshRunning()
    }

    func isClosing(_ bundleID: String) -> Bool { closing.contains(bundleID) }

    func refreshRunning() {
        let processes = NSWorkspace.shared.runningApplications.compactMap { app -> OpenApps.Process? in
            guard let id = app.bundleIdentifier else { return nil }
            return OpenApps.Process(bundleID: id, pid: app.processIdentifier,
                                    isRegular: app.activationPolicy == .regular, isTerminated: app.isTerminated)
        }
        let alive = OpenApps.running(processes)
        let open = OpenApps.open(processes, windows: Self.windows(), closing: closing)
        if alive != running { running = alive }
        if open != self.open { self.open = open }
    }

    /// The window server's list: owner, layer, size and opacity are readable without the Screen Recording
    /// permission (titles are not, and are not needed).
    private static func windows() -> [OpenApps.Window] {
        guard let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return OpenApps.Window(pid: pid, layer: layer, size: frame.size,
                                   alpha: info[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }
}
