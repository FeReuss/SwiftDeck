import Foundation

/// The apps TV mode opened last, newest first. Games keep their own history (`PlaySessionStore`); the home's
/// Recents row merges both (`TVHome.recents`).
public struct DesktopRecents: Codable, Equatable {
    public struct Entry: Codable, Equatable {
        public let bundleID: String
        public let opened: Date
    }

    public static let limit = 30
    public static let currentVersion = 1

    public var version = DesktopRecents.currentVersion
    public private(set) var apps: [Entry] = []

    public init(apps: [Entry] = []) { self.apps = Array(apps.prefix(Self.limit)) }

    /// The app opened now goes to the front; older entries past `limit` drop.
    public mutating func note(_ bundleID: String, at date: Date) {
        apps.removeAll { $0.bundleID == bundleID }
        apps.insert(Entry(bundleID: bundleID, opened: date), at: 0)
        if apps.count > Self.limit { apps.removeLast(apps.count - Self.limit) }
    }

    public mutating func forget(_ bundleID: String) { apps.removeAll { $0.bundleID == bundleID } }

    private enum CodingKeys: String, CodingKey { case version, apps }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        apps = Array((try container.decodeIfPresent([Entry].self, forKey: .apps) ?? []).prefix(Self.limit))
    }
}

/// The one writer of `tv-recents.json`. A file it cannot read is kept aside (`.unreadable`), never overwritten in
/// silence: Recents starts empty and the old file stays for inspection.
public final class DesktopRecentsStore {
    public let url: URL
    public private(set) var recents: DesktopRecents

    public init(directory: URL = AppData.supportRoot) {
        url = directory.appendingPathComponent("tv-recents.json")
        recents = DesktopRecents()
        guard let data = try? Data(contentsOf: url) else { return }
        if let decoded = try? JSONDecoder.recents.decode(DesktopRecents.self, from: data) {
            recents = decoded
        } else {
            let aside = url.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: url, to: aside)
        }
    }

    public func note(_ bundleID: String, at date: Date = Date()) {
        recents.note(bundleID, at: date)
        save()
    }

    public func forget(_ bundleID: String) {
        recents.forget(bundleID)
        save()
    }

    /// Written whole to a temporary file in the same folder, then swapped in one step.
    private func save() {
        guard let data = try? JSONEncoder.recents.encode(recents) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

private extension JSONDecoder {
    static var recents: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension JSONEncoder {
    static var recents: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}
