import Foundation

/// An app installed on this Mac, as TV mode lists it. Read from its bundle; TV mode never writes to another app.
public struct MacApp: Identifiable, Hashable, Sendable {
    public var id: String { bundleID }
    public let bundleID: String
    public let name: String
    public let url: URL
    /// Its `LSApplicationCategoryType` is a games category: TV mode opens it full screen and leaves the
    /// controller to it.
    public let isGame: Bool

    public init(bundleID: String, name: String, url: URL, isGame: Bool) {
        self.bundleID = bundleID
        self.name = name
        self.url = url
        self.isGame = isGame
    }

    /// Game stores and launchers declare the games category too, but they are apps driven like any other (a list,
    /// buttons, fields): they open in the app area and keep SwiftDeck's controls.
    public static let launchers: Set<String> = [
        "com.valvesoftware.steam", "com.epicgames.EpicGamesLauncher", "com.blizzard.bnetlauncher",
        "net.battle.app", "com.gog.galaxy", "com.heroicgameslauncher.hgl", "io.itch.mac", "com.apple.games",
        "com.codeweavers.CrossOver", "com.isaacmarovitz.Whisky", "com.ea.app",
    ]

    /// A game for TV mode: its category says so and it is not a launcher.
    public static func isGame(bundleID: String?, category: String?) -> Bool {
        isGameCategory(category) && !launchers.contains(bundleID ?? "")
    }

    /// `public.app-category.games` and its subcategories (`public.app-category.action-games`, …).
    public static func isGameCategory(_ category: String?) -> Bool {
        guard let category = category?.lowercased() else { return false }
        return category == "public.app-category.games" || category.hasSuffix("-games")
    }
}

/// All apps' shoulder jump: the first app of the next (or previous) initial letter, as a console's long lists do.
public enum LetterJump {
    /// The letter a name files under: its first letter or digit, accents and case folded ("Éclair" → "E").
    public static func initial(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard let first = folded.first(where: { $0.isLetter || $0.isNumber }) else { return "#" }
        return first.isNumber ? "#" : String(first).uppercased()
    }

    /// The index of the first name under the next letter (forward) or the first name of the current letter, then
    /// the previous letter (backward); the same index at either end.
    public static func target(in names: [String], from index: Int, forward: Bool) -> Int {
        guard names.indices.contains(index) else { return index }
        let letter = initial(names[index])
        if forward {
            return names[(index + 1)...].firstIndex { initial($0) != letter } ?? index
        }
        let start = names[..<index].lastIndex { initial($0) != letter }.map { $0 + 1 } ?? 0
        if start < index { return start }
        guard index > 0 else { return index }
        let previous = initial(names[index - 1])
        return names[..<index].lastIndex { initial($0) != previous }.map { $0 + 1 } ?? 0
    }
}

/// Finds the apps of the standard folders: every `.app` at the top of a root, and inside plain folders below it
/// (`/System/Applications/Utilities`, a vendor folder in `/Applications`) up to `maxDepth`. App contents are never
/// entered. Background-only agents (`LSUIElement`, `LSBackgroundOnly`) and bundles without an identifier are
/// skipped; the first copy of a bundle ID wins, in root order.
public struct MacAppScanner {
    public var fileManager: FileManager
    public var maxDepth: Int
    /// The name shown for a bundle: Finder's localized name by default.
    public var displayName: (URL) -> String

    public init(fileManager: FileManager = .default, maxDepth: Int = 2,
                displayName: ((URL) -> String)? = nil) {
        self.fileManager = fileManager
        self.maxDepth = maxDepth
        self.displayName = displayName ?? { url in
            let name = fileManager.displayName(atPath: url.path)
            return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        }
    }

    /// System apps first, then the user's: the order decides which copy of a duplicated bundle ID is kept.
    public static func standardRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [URL(fileURLWithPath: "/System/Applications"),
         URL(fileURLWithPath: "/Applications"),
         home.appendingPathComponent("Applications")]
    }

    /// Apps that live outside the roots but belong on a Mac's list.
    public static let standardExtras = [URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]

    /// Every app found, sorted by name. `excluding` drops bundle IDs (Arcane itself, games of the library).
    /// `games`: the roots are game locations (`GameLocations`): every app found is a game, but the library's own
    /// builds, which the library lists.
    public func scan(roots: [URL], extras: [URL] = [], excluding: Set<String> = [], games: Bool = false) -> [MacApp] {
        var seen = Set<String>()
        var apps: [MacApp] = []
        func add(_ url: URL) {
            guard let info = Self.info(at: url), !(games && GameLocations.isLibraryBuild(info: info)),
                  let found = read(url, info: info), !excluding.contains(found.bundleID),
                  seen.insert(found.bundleID).inserted else { return }
            apps.append(games ? MacApp(bundleID: found.bundleID, name: found.name, url: found.url, isGame: true) : found)
        }
        for root in roots { walk(root, depth: 0, found: add) }
        extras.forEach(add)
        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func walk(_ folder: URL, depth: Int, found: (URL) -> Void) {
        guard depth <= maxDepth,
              let items = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                               options: [.skipsHiddenFiles]) else { return }
        for item in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if item.pathExtension == "app" {
                found(item)
            } else if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                walk(item, depth: depth + 1, found: found)
            }
        }
    }

    /// The games found in game locations join the apps; a game's entry wins over the same app found elsewhere
    /// (a game kept in /Applications without the games category). Sorted by name.
    public static func merged(_ apps: [MacApp], games: [MacApp]) -> [MacApp] {
        let ids = Set(games.map(\.bundleID))
        return (apps.filter { !ids.contains($0.bundleID) } + games)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func info(at url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url.appendingPathComponent("Contents/Info.plist")) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    /// The app a bundle describes, or nil when it is not a launchable foreground app.
    public func read(_ url: URL) -> MacApp? {
        Self.info(at: url).flatMap { read(url, info: $0) }
    }

    private func read(_ url: URL, info: [String: Any]) -> MacApp? {
        guard let bundleID = info["CFBundleIdentifier"] as? String, !bundleID.isEmpty else { return nil }
        // Finder is the one app whose package type is its own (FNDR); anything else that is not APPL is no app.
        if let type = info["CFBundlePackageType"] as? String, !Self.appPackageTypes.contains(type) { return nil }
        if Self.flag(info["LSUIElement"]) || Self.flag(info["LSBackgroundOnly"]) { return nil }
        let name = displayName(url)
        return MacApp(bundleID: bundleID, name: name.isEmpty ? url.deletingPathExtension().lastPathComponent : name,
                      url: url, isGame: MacApp.isGame(bundleID: bundleID,
                                                      category: info["LSApplicationCategoryType"] as? String))
    }

    static let appPackageTypes: Set<String> = ["APPL", "FNDR"]

    /// Info.plist booleans come as Bool, number or string ("1", "YES").
    private static func flag(_ value: Any?) -> Bool {
        switch value {
        case let bool as Bool: return bool
        case let number as NSNumber: return number.boolValue
        case let string as String: return ["1", "yes", "true"].contains(string.lowercased())
        default: return false
        }
    }
}
