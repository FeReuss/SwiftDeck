import Foundation

/// A tile on TV mode's home.
public enum TVHomeTile: Hashable, Sendable {
    case game(UUID)
    case app(String)
    /// Games: the whole library (Spotlight).
    case library
    /// The last tile of Games: where games are looked for (`GameLocations`), to add a folder or an app.
    case gameLocations
    /// The last tile of Apps: every app (the launcher).
    case allApps
    /// Get started: the Accessibility permission TV mode needs, while it is missing.
    case allowAccess

    public var key: String {
        switch self {
        case .game(let id): return "game:\(id.uuidString)"
        case .app(let bundleID): return "app:\(bundleID)"
        case .library: return "library"
        case .gameLocations: return "gameLocations"
        case .allApps: return "allApps"
        case .allowAccess: return "allowAccess"
        }
    }
}

public enum TVHomeRowKind: String, CaseIterable, Sendable {
    case setup, recents, games, apps
}

public struct TVHomeRow: Equatable, Sendable {
    public let kind: TVHomeRowKind
    public let tiles: [TVHomeTile]

    public init(kind: TVHomeRowKind, tiles: [TVHomeTile]) {
        self.kind = kind
        self.tiles = tiles
    }
}

/// The home's rows, as Google TV's: what was used last, then the games, then the apps.
public enum TVHome {
    public static let recentsLimit = 12

    /// Recents mixes games and apps by the time they were last used, newest first. Apps that are no longer
    /// installed and games no longer in the library are left out by the caller's lists.
    public static func recents(games: [(id: UUID, date: Date)], apps: [(bundleID: String, date: Date)],
                               limit: Int = recentsLimit) -> [TVHomeTile] {
        let merged = games.map { (tile: TVHomeTile.game($0.id), date: $0.date) }
            + apps.map { (tile: TVHomeTile.app($0.bundleID), date: $0.date) }
        return merged.sorted { $0.date > $1.date }.prefix(limit).map(\.tile)
    }

    /// The pinned apps with one moved `delta` places along the row, clamped; unchanged when it is not pinned.
    public static func moving(_ bundleID: String, by delta: Int, in pinned: [String]) -> [String] {
        guard let index = pinned.firstIndex(of: bundleID) else { return pinned }
        let target = min(max(index + delta, 0), pinned.count - 1)
        var list = pinned
        list.remove(at: index)
        list.insert(bundleID, at: target)
        return list
    }

    /// The Mac's own games for the Games row (outside Steam and the library): the most recently opened first,
    /// then the others by name.
    public static func macGames(_ apps: [MacApp], opened: [String: Date]) -> [String] {
        apps.filter(\.isGame).sorted { lhs, rhs in
            switch (opened[lhs.bundleID], opened[rhs.bundleID]) {
            case let (l?, r?): return l > r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }.map(\.bundleID)
    }

    /// Get started first while the Accessibility permission is missing; Recents only when there is something to
    /// show; Games (the library's, then the Mac's own games) always ends with the library and Add games, Apps with
    /// All apps.
    public static func rows(recents: [TVHomeTile], games: [UUID], macGames: [String] = [], pinnedApps: [String],
                            needsAccess: Bool = false) -> [TVHomeRow] {
        var rows: [TVHomeRow] = []
        if needsAccess { rows.append(TVHomeRow(kind: .setup, tiles: [.allowAccess])) }
        if !recents.isEmpty { rows.append(TVHomeRow(kind: .recents, tiles: recents)) }
        rows.append(TVHomeRow(kind: .games,
                              tiles: games.map(TVHomeTile.game) + macGames.map(TVHomeTile.app) + [.library, .gameLocations]))
        rows.append(TVHomeRow(kind: .apps, tiles: pinnedApps.map(TVHomeTile.app) + [.allApps]))
        return rows
    }
}

/// Where the home's focus sits. Each row remembers its own column, as Google TV does: going down and back up
/// returns to the tile that was selected there.
public struct TVHomeState: Equatable {
    public var row: TVHomeRowKind?
    public private(set) var columns: [TVHomeRowKind: Int] = [:]

    public init(row: TVHomeRowKind? = nil) { self.row = row }

    public func column(in kind: TVHomeRowKind) -> Int { columns[kind] ?? 0 }

    public func selectedTile(in rows: [TVHomeRow]) -> TVHomeTile? {
        guard let row, let found = rows.first(where: { $0.kind == row }), !found.tiles.isEmpty else { return nil }
        return found.tiles[min(column(in: row), found.tiles.count - 1)]
    }

    /// Keeps the focus on a row that still exists, else the first; columns are clamped to their rows.
    public mutating func reconcile(with rows: [TVHomeRow]) {
        for found in rows {
            columns[found.kind] = min(column(in: found.kind), max(found.tiles.count - 1, 0))
        }
        if row == nil || !rows.contains(where: { $0.kind == row }) {
            // Get started takes the focus while it is there: nothing works over apps without it.
            row = rows.first { $0.kind == .setup }?.kind ?? rows.first { $0.kind == .games }?.kind ?? rows.first?.kind
        }
    }

    /// Up and down change rows (keeping each row's column), left and right move along the row, clamped.
    @discardableResult
    public mutating func move(_ direction: MoveDirection, in rows: [TVHomeRow]) -> Bool {
        reconcile(with: rows)
        guard let row, let index = rows.firstIndex(where: { $0.kind == row }) else { return false }
        switch direction {
        case .up, .down:
            let next = index + (direction == .up ? -1 : 1)
            guard rows.indices.contains(next) else { return false }
            self.row = rows[next].kind
            return true
        case .left, .right:
            let count = rows[index].tiles.count
            let current = column(in: row)
            let next = min(max(current + (direction == .left ? -1 : 1), 0), max(count - 1, 0))
            guard next != current else { return false }
            columns[row] = next
            return true
        }
    }

    /// Selects a tile directly (a click). A tile can sit in two rows (Recents and Games): the row is given.
    public mutating func select(row kind: TVHomeRowKind, column: Int) {
        row = kind
        columns[kind] = max(column, 0)
    }
}
