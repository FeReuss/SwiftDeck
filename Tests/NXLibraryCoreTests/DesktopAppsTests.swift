import XCTest
@testable import NXLibraryCore

/// TV mode's app list, recents and home rows.
final class DesktopAppsTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("desktop-apps-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    @discardableResult
    private func makeApp(_ path: String, _ info: [String: Any]) throws -> URL {
        let url = root.appendingPathComponent(path)
        let contents = url.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        return url
    }

    private var scanner: MacAppScanner {
        MacAppScanner(displayName: { $0.deletingPathExtension().lastPathComponent })
    }

    func testScanFindsAppsInFoldersAndSkipsAgentsAndAppContents() throws {
        try makeApp("Apps/Safari.app", ["CFBundleIdentifier": "com.apple.Safari"])
        try makeApp("Apps/Utilities/Terminal.app", ["CFBundleIdentifier": "com.apple.Terminal"])
        try makeApp("Apps/Agent.app", ["CFBundleIdentifier": "com.example.agent", "LSUIElement": true])
        try makeApp("Apps/Daemon.app", ["CFBundleIdentifier": "com.example.daemon", "LSBackgroundOnly": "1"])
        try makeApp("Apps/NoID.app", ["CFBundleName": "No ID"])
        try makeApp("Apps/Plugin.app", ["CFBundleIdentifier": "com.example.plugin", "CFBundlePackageType": "BNDL"])
        // An app inside another app's bundle is part of it, not an app of the Mac.
        try makeApp("Apps/Host.app/Contents/Helpers/Helper.app", ["CFBundleIdentifier": "com.example.helper"])
        try makeApp("Apps/Host.app", ["CFBundleIdentifier": "com.example.host"])
        try makeApp("Apps/Chess.app", ["CFBundleIdentifier": "com.apple.Chess",
                                       "LSApplicationCategoryType": "public.app-category.board-games"])

        let apps = scanner.scan(roots: [root.appendingPathComponent("Apps")])

        XCTAssertEqual(apps.map(\.bundleID), ["com.apple.Chess", "com.example.host", "com.apple.Safari",
                                              "com.apple.Terminal"])
        XCTAssertEqual(apps.first { $0.bundleID == "com.apple.Chess" }?.isGame, true)
        XCTAssertEqual(apps.first { $0.bundleID == "com.apple.Safari" }?.isGame, false)
    }

    func testFirstRootWinsAndExclusionsDrop() throws {
        try makeApp("System/Music.app", ["CFBundleIdentifier": "com.apple.Music"])
        try makeApp("User/Music.app", ["CFBundleIdentifier": "com.apple.Music"])
        try makeApp("User/Game.app", ["CFBundleIdentifier": "local.game"])
        // Finder's Info.plist names its own package type, FNDR, not APPL.
        let extra = try makeApp("Core/Finder.app", ["CFBundleIdentifier": "com.apple.finder", "CFBundlePackageType": "FNDR"])

        let apps = scanner.scan(roots: [root.appendingPathComponent("System"), root.appendingPathComponent("User")],
                                extras: [extra], excluding: ["local.game"])

        XCTAssertEqual(apps.map(\.bundleID), ["com.apple.finder", "com.apple.Music"])
        XCTAssertEqual(apps.first { $0.bundleID == "com.apple.Music" }?.url.resolvingSymlinksInPath().path,
                       root.appendingPathComponent("System/Music.app").resolvingSymlinksInPath().path)
    }

    func testLaunchersAreNotGames() {
        XCTAssertFalse(MacApp.isGame(bundleID: "com.valvesoftware.steam", category: "public.app-category.games"))
        XCTAssertFalse(MacApp.isGame(bundleID: "com.apple.games", category: "public.app-category.games"))
        XCTAssertTrue(MacApp.isGame(bundleID: "com.example.chess", category: "public.app-category.board-games"))
    }

    func testGameCategories() {
        XCTAssertTrue(MacApp.isGameCategory("public.app-category.games"))
        XCTAssertTrue(MacApp.isGameCategory("public.app-category.action-games"))
        XCTAssertFalse(MacApp.isGameCategory("public.app-category.productivity"))
        XCTAssertFalse(MacApp.isGameCategory(nil))
    }

    func testRecentsMoveToFrontAndCap() {
        var recents = DesktopRecents()
        for index in 0..<(DesktopRecents.limit + 5) {
            recents.note("app.\(index)", at: Date(timeIntervalSince1970: Double(index)))
        }
        recents.note("app.10", at: Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(recents.apps.count, DesktopRecents.limit)
        XCTAssertEqual(recents.apps.first?.bundleID, "app.10")
        XCTAssertEqual(recents.apps.filter { $0.bundleID == "app.10" }.count, 1)
    }

    func testRecentsStoreKeepsAnUnreadableFileAside() throws {
        let file = root.appendingPathComponent("tv-recents.json")
        try Data("not json".utf8).write(to: file)
        let store = DesktopRecentsStore(directory: root)
        XCTAssertTrue(store.recents.apps.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.appendingPathExtension("unreadable").path))

        store.note("com.apple.Safari", at: Date(timeIntervalSince1970: 5))
        let reread = DesktopRecentsStore(directory: root)
        XCTAssertEqual(reread.recents.apps.map(\.bundleID), ["com.apple.Safari"])
    }

    func testRecentsMixGamesAndAppsByDate() {
        let game = UUID()
        let tiles = TVHome.recents(games: [(game, Date(timeIntervalSince1970: 20))],
                                   apps: [("a", Date(timeIntervalSince1970: 30)), ("b", Date(timeIntervalSince1970: 10))])
        XCTAssertEqual(tiles, [.app("a"), .game(game), .app("b")])
    }

    func testRowsEndWithLibraryAndAllAppsAndSkipEmptyRecents() {
        let game = UUID()
        let rows = TVHome.rows(recents: [], games: [game], pinnedApps: ["com.apple.Safari"])
        XCTAssertEqual(rows.map(\.kind), [.games, .apps])
        XCTAssertEqual(rows[0].tiles, [.game(game), .library, .gameLocations])
        XCTAssertEqual(rows[1].tiles, [.app("com.apple.Safari"), .allApps])
    }

    func testHomeFocusKeepsEachRowsColumn() {
        let games = [UUID(), UUID(), UUID()]
        let rows = TVHome.rows(recents: [.app("x"), .app("y")], games: games, pinnedApps: ["p"])
        var state = TVHomeState()
        state.reconcile(with: rows)
        XCTAssertEqual(state.row, .games)
        XCTAssertTrue(state.move(.right, in: rows))
        XCTAssertTrue(state.move(.right, in: rows))
        XCTAssertEqual(state.selectedTile(in: rows), .game(games[2]))
        XCTAssertTrue(state.move(.down, in: rows))
        XCTAssertEqual(state.selectedTile(in: rows), .app("p"))
        XCTAssertTrue(state.move(.up, in: rows))
        XCTAssertEqual(state.selectedTile(in: rows), .game(games[2]))
        XCTAssertTrue(state.move(.up, in: rows))
        XCTAssertEqual(state.selectedTile(in: rows), .app("x"))
        XCTAssertFalse(state.move(.up, in: rows))
        XCTAssertFalse(state.move(.left, in: rows))
    }

    func testHomeFocusSurvivesARowThatDisappears() {
        let rows = TVHome.rows(recents: [.app("x")], games: [], pinnedApps: [])
        var state = TVHomeState(row: .recents)
        state.reconcile(with: rows)
        let fewer = TVHome.rows(recents: [], games: [], pinnedApps: [])
        state.reconcile(with: fewer)
        XCTAssertEqual(state.row, .games)
        XCTAssertEqual(state.selectedTile(in: fewer), .library)
    }
}

final class TVHomeRowsTests: XCTestCase {
    func testGetStartedLeadsWhileAccessIsMissing() {
        let rows = TVHome.rows(recents: [], games: [], pinnedApps: [], needsAccess: true)
        XCTAssertEqual(rows.map(\.kind), [.setup, .games, .apps])
        var state = TVHomeState()
        state.reconcile(with: rows)
        XCTAssertEqual(state.selectedTile(in: rows), .allowAccess)
        // Once allowed, the row goes and the focus lands on Games.
        let after = TVHome.rows(recents: [], games: [], pinnedApps: [])
        state.reconcile(with: after)
        XCTAssertEqual(state.row, .games)
    }

    func testMacGamesRecentFirstThenByName() {
        func app(_ id: String, _ name: String, game: Bool = true) -> MacApp {
            MacApp(bundleID: id, name: name, url: URL(fileURLWithPath: "/Applications/\(name).app"), isGame: game)
        }
        let apps = [app("c", "Chess"), app("z", "Zork"), app("a", "Anagram"), app("s", "Safari", game: false)]
        XCTAssertEqual(TVHome.macGames(apps, opened: ["z": Date(timeIntervalSince1970: 5)]), ["z", "a", "c"])
    }

    func testTheMacsOwnGamesJoinTheGamesRowBeforeTheLibrary() {
        let game = UUID()
        let rows = TVHome.rows(recents: [], games: [game], macGames: ["com.example.game"], pinnedApps: [])
        XCTAssertEqual(rows.first { $0.kind == .games }?.tiles,
                       [.game(game), .app("com.example.game"), .library, .gameLocations])
    }
}

final class LetterJumpTests: XCTestCase {
    private let names = ["1Password", "Calculator", "Calendar", "Chess", "Éclair", "Excel", "Finder", "Safari"]

    func testForwardJumpsToTheNextLetter() {
        XCTAssertEqual(LetterJump.target(in: names, from: 0, forward: true), 1)
        XCTAssertEqual(LetterJump.target(in: names, from: 1, forward: true), 4, "C… then É/E, accents folded")
        XCTAssertEqual(LetterJump.target(in: names, from: 4, forward: true), 6)
        XCTAssertEqual(LetterJump.target(in: names, from: 7, forward: true), 7, "stays at the end")
    }

    func testBackwardGoesToTheLettersStartThenThePreviousLetter() {
        XCTAssertEqual(LetterJump.target(in: names, from: 3, forward: false), 1, "start of C first")
        XCTAssertEqual(LetterJump.target(in: names, from: 1, forward: false), 0, "then the previous letter")
        XCTAssertEqual(LetterJump.target(in: names, from: 6, forward: false), 4)
        XCTAssertEqual(LetterJump.target(in: names, from: 0, forward: false), 0)
        XCTAssertEqual(LetterJump.initial("éclair"), "E")
        XCTAssertEqual(LetterJump.initial("1Password"), "#")
    }
}

final class PinnedOrderTests: XCTestCase {
    func testMovingAPinClamps() {
        XCTAssertEqual(TVHome.moving("b", by: -1, in: ["a", "b", "c"]), ["b", "a", "c"])
        XCTAssertEqual(TVHome.moving("b", by: 5, in: ["a", "b", "c"]), ["a", "c", "b"])
        XCTAssertEqual(TVHome.moving("a", by: -1, in: ["a", "b"]), ["a", "b"])
        XCTAssertEqual(TVHome.moving("x", by: 1, in: ["a", "b"]), ["a", "b"])
        XCTAssertTrue(DesktopTool.tools(split: true).contains(.swapSides))
        XCTAssertFalse(DesktopTool.tools(split: false).contains(.swapSides))
    }
}
