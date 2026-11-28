import XCTest
@testable import NXLibraryCore

/// Where games are looked for besides the library's folder: folders and single apps, kept tidy.
final class GameLocationsTests: XCTestCase {
    func testAddsStandardizedPathsOnceAndNeverADisk() {
        let first = GameLocations.adding(["/Users/me/Games/", "/Users/me/Games", "/Users/me/x/../Ports/Game.app"],
                                         to: [])
        XCTAssertEqual(first.list, ["/Users/me/Games", "/Users/me/Ports/Game.app"])
        XCTAssertEqual(first.rejected, [])
        let second = GameLocations.adding(["/", "/Volumes/External", "/Volumes/External/Games"], to: first.list)
        XCTAssertEqual(second.list, first.list + ["/Volumes/External/Games"])
        XCTAssertEqual(second.rejected, ["/", "/Volumes/External"])
        XCTAssertEqual(GameLocations.removing("/Users/me/Games", from: second.list),
                       ["/Users/me/Ports/Game.app", "/Volumes/External/Games"])
    }

    func testFoldersAndAppsAreTold() {
        XCTAssertEqual(GameLocations.kind(of: "/Games/Hades.app"), .app)
        XCTAssertEqual(GameLocations.kind(of: "/Games/Hades.APP"), .app)
        XCTAssertEqual(GameLocations.kind(of: "/Games"), .folder)
        let split = GameLocations.split(["/Games", "/Ports/Game.app"])
        XCTAssertEqual(split.folders.map(\.path), ["/Games"])
        XCTAssertEqual(split.apps.map(\.path), ["/Ports/Game.app"])
    }

    func testLibraryBuildsAreLeftToTheLibrary() {
        XCTAssertTrue(GameLocations.isLibraryBuild(info: ["DMTitleID": "01007EF00011E000"]))
        XCTAssertTrue(GameLocations.isLibraryBuild(info: ["CFBundleIdentifier": "org.nxnative.01007EF00011E000"]))
        XCTAssertFalse(GameLocations.isLibraryBuild(info: ["CFBundleIdentifier": "com.supergiant.hades"]))
    }

    func testEveryAppOfAGameLocationIsAGameButTheLibrarysBuilds() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        func app(_ path: String, _ info: [String: Any]) throws {
            let contents = root.appendingPathComponent(path).appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
        try app("Games/Hades.app", ["CFBundleIdentifier": "com.supergiant.hades", "CFBundleName": "Hades"])
        try app("Games/Studio/Celeste.app", ["CFBundleIdentifier": "com.mattmakesgames.celeste"])
        try app("Games/Game.app", ["CFBundleIdentifier": "org.nxnative.01007EF00011E000"])
        try app("Loose/Notes.app", ["CFBundleIdentifier": "com.example.notes"])
        let scanner = MacAppScanner(displayName: { $0.deletingPathExtension().lastPathComponent })
        let games = scanner.scan(roots: [root.appendingPathComponent("Games")],
                                 extras: [root.appendingPathComponent("Loose/Notes.app")], games: true)
        XCTAssertEqual(games.map(\.bundleID), ["com.mattmakesgames.celeste", "com.supergiant.hades", "com.example.notes"])
        XCTAssertTrue(games.allSatisfy(\.isGame))

        let plain = MacApp(bundleID: "com.example.notes", name: "Notes", url: URL(fileURLWithPath: "/Applications/Notes.app"),
                           isGame: false)
        let safari = MacApp(bundleID: "com.apple.Safari", name: "Safari", url: URL(fileURLWithPath: "/Applications/Safari.app"),
                            isGame: false)
        let merged = MacAppScanner.merged([plain, safari], games: games)
        XCTAssertEqual(merged.map(\.name), ["Celeste", "Hades", "Notes", "Safari"])
        XCTAssertEqual(merged.first { $0.bundleID == "com.example.notes" }?.isGame, true, "the game location wins")
    }
}
