import Foundation

/// Where SwiftDeck looks for games besides the library's own folder (Settings → TV mode → Game locations, and the
/// Games row's Add games tile): folders searched for apps, and single apps. An nxnative build found there joins
/// the library; any other app found there is a game of the Mac (the Games row, full screen, the controller its own).
public enum GameLocations {
    public enum Kind: Equatable, Sendable {
        case folder, app
    }

    public static func kind(of path: String) -> Kind {
        URL(fileURLWithPath: path).pathExtension.lowercased() == "app" ? .app : .folder
    }

    /// The list with `paths` added at its end, standardized and without duplicates. A disk's root is never added
    /// (a search of a whole disk takes minutes and finds every app): it comes back in `rejected`.
    public static func adding(_ paths: [String], to list: [String]) -> (list: [String], rejected: [String]) {
        var result = list
        var rejected: [String] = []
        for path in paths {
            let standard = URL(fileURLWithPath: path).standardizedFileURL.path
            if isDiskRoot(standard) {
                rejected.append(standard)
            } else if !result.contains(standard) {
                result.append(standard)
            }
        }
        return (result, rejected)
    }

    public static func removing(_ path: String, from list: [String]) -> [String] {
        list.filter { $0 != path }
    }

    /// The folders to search and the single apps of a list.
    public static func split(_ list: [String]) -> (folders: [URL], apps: [URL]) {
        let urls = list.map { URL(fileURLWithPath: $0) }
        return (urls.filter { kind(of: $0.path) == .folder }, urls.filter { kind(of: $0.path) == .app })
    }

    /// `/` and `/Volumes/<disk>`.
    static func isDiskRoot(_ path: String) -> Bool {
        let parts = path.split(separator: "/")
        return parts.isEmpty || (parts.count == 2 && parts[0] == "Volumes")
    }

    /// A build of the library (nxnative): a title ID in its Info.plist, or nxnative's bundle prefix. The library
    /// lists it with its covers; it is never a plain game of the Mac.
    public static func isLibraryBuild(info: [String: Any]) -> Bool {
        if let title = info["DMTitleID"] as? String, !title.isEmpty { return true }
        return (info["CFBundleIdentifier"] as? String)?.hasPrefix("org.nxnative.") == true
    }
}
