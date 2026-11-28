import XCTest
@testable import NXLibraryCore

/// An app's page: the store's listing and the bundle's own facts.
final class DesktopAppPageTests: XCTestCase {
    private let lookup = #"""
    {"resultCount": 2, "results": [
      {"bundleId": "com.other.app", "trackName": "Other"},
      {"bundleId": "com.example.notes", "trackName": "Notes Pro", "artistName": "Example Ltd",
       "description": "  Write things down.  ", "primaryGenreName": "Productivity", "averageUserRating": 4.5,
       "artworkUrl512": "https://is1-ssl.mzstatic.com/image/512.png",
       "screenshotUrls": ["https://is1-ssl.mzstatic.com/image/1.png", "http://is1-ssl.mzstatic.com/image/2.png",
                          "https://evil.example.com/3.png", "https://is2-ssl.mzstatic.com/image/4.png"]}
    ]}
    """#

    func testParsesTheMatchingListingAndKeepsOnlyApplesImageServers() throws {
        let listing = try XCTUnwrap(AppStoreLookup.parse(Data(lookup.utf8), bundleID: "com.example.notes"))
        XCTAssertEqual(listing.name, "Notes Pro")
        XCTAssertEqual(listing.developer, "Example Ltd")
        XCTAssertEqual(listing.description, "Write things down.")
        XCTAssertEqual(listing.genre, "Productivity")
        XCTAssertEqual(listing.rating, 4.5)
        XCTAssertEqual(listing.screenshots.map(\.absoluteString),
                       ["https://is1-ssl.mzstatic.com/image/1.png", "https://is2-ssl.mzstatic.com/image/4.png"],
                       "plain http and other hosts are dropped")
        XCTAssertNil(AppStoreLookup.parse(Data(lookup.utf8), bundleID: "com.apple.Safari"))
        XCTAssertNil(AppStoreLookup.parse(Data("not json".utf8), bundleID: "x"))
    }

    func testLookupURLSendsOnlyTheBundleIDAndRegion() throws {
        let url = try XCTUnwrap(AppStoreLookup.url(bundleID: "com.example.notes", country: "es"))
        XCTAssertEqual(url.host, "itunes.apple.com")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(Set(items.map(\.name)), ["bundleId", "entity", "country"])
    }

    func testCacheKeepsListingsAndMissesForAWeek() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("appstore-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let listing = try XCTUnwrap(AppStoreLookup.parse(Data(lookup.utf8), bundleID: "com.example.notes"))
        AppStoreLookup.keep(listing, for: "com.example.notes", directory: folder)
        AppStoreLookup.keep(nil, for: "com.apple.Safari", directory: folder)
        XCTAssertEqual(AppStoreLookup.cached("com.example.notes", directory: folder, now: Date()), .some(listing))
        XCTAssertEqual(AppStoreLookup.cached("com.apple.Safari", directory: folder, now: Date()), .some(nil))
        XCTAssertNil(AppStoreLookup.cached("com.unknown", directory: folder, now: Date()))
        XCTAssertNil(AppStoreLookup.cached("com.example.notes", directory: folder,
                                           now: Date().addingTimeInterval(8 * 24 * 3600)), "a week later it asks again")
    }

    func testFacts() {
        let home = URL(fileURLWithPath: "/Users/someone")
        XCTAssertEqual(AppFacts.place(of: URL(fileURLWithPath: "/System/Applications/Notes.app"), home: home), .system)
        XCTAssertEqual(AppFacts.place(of: URL(fileURLWithPath: "/Applications/Safari.app"), home: home), .applications)
        XCTAssertEqual(AppFacts.place(of: URL(fileURLWithPath: "/Users/someone/Applications/X.app"), home: home), .user)
        XCTAssertFalse(AppFacts.canUninstall(URL(fileURLWithPath: "/System/Applications/Notes.app"), home: home))
        XCTAssertTrue(AppFacts.canUninstall(URL(fileURLWithPath: "/Applications/Slack.app"), home: home))

        XCTAssertEqual(AppFacts.developer(certificate: "Developer ID Application: Google LLC (EQHXZ8M8AV)"), "Google LLC")
        XCTAssertEqual(AppFacts.developer(certificate: "Apple Mac OS Application Signing"), "Apple")
        XCTAssertEqual(AppFacts.developer(certificate: "Software Signing"), "Apple")
        XCTAssertNil(AppFacts.developer(certificate: nil))
        XCTAssertEqual(AppFacts.category("public.app-category.developer-tools"), "Developer Tools")
        XCTAssertNil(AppFacts.category(nil))
    }

    func testQuickMenuOrderAndStart() {
        // Front first, then by when each was last in front, then the never-seen in their order.
        XCTAssertEqual(AppSwitcher.order(open: [1, 2, 3, 4], lastActive: [2: 10, 3: 30, 4: 20], front: 4), [4, 3, 2, 1])
        let menu = AppSwitcher.menu(apps: [4, 3, 2], canClose: true)
        XCTAssertEqual(menu.items, [.app(4), .app(3), .app(2), .home, .close, .sleep])
        XCTAssertEqual(menu.selected, .app(3), "it opens on the app used before, as Command-Tab does")
        XCTAssertEqual(AppSwitcher.menu(apps: [4], canClose: true).selected, .home)
        XCTAssertEqual(AppSwitcher.menu(apps: [], canClose: false).items, [.home, .sleep])
        XCTAssertTrue(QuickMenuItem.sleep.needsConfirmation && QuickMenuItem.close.needsConfirmation)
        XCTAssertFalse(QuickMenuItem.home.needsConfirmation)
    }

    func testClosingNeedsASecondA() {
        var menu = DesktopMenu<QuickMenuItem>(items: [.app(1), .home, .close], index: 2)
        XCTAssertNil(menu.choose(needsConfirmation: { $0 == .close }))
        XCTAssertEqual(menu.armed, .close)
        XCTAssertEqual(menu.choose(needsConfirmation: { $0 == .close }), .close)
        // Moving away disarms.
        XCTAssertNil(menu.choose(needsConfirmation: { $0 == .close }))
        XCTAssertTrue(menu.move(.left))
        XCTAssertNil(menu.armed)
        XCTAssertFalse(menu.move(.up), "one row: up and down do nothing")
        XCTAssertEqual(menu.choose(needsConfirmation: { $0 == .close }), .home)
    }
}

/// TV mode changes one of the player's macOS settings (the Dock's autohide): it must always put it back.
final class DockAutohideTests: XCTestCase {
    private func dock(_ on: Bool) -> (DockAutohide, () -> Bool, () -> [Bool]) {
        var state = on
        var writes: [Bool] = []
        let marker = UserDefaults(suiteName: "dock-test-\(UUID().uuidString)")!
        let dock = DockAutohide(isOn: { state }, apply: { state = $0; writes.append($0) }, marker: marker)
        return (dock, { state }, { writes })
    }

    func testHidesAShownDockAndPutsItBack() {
        let (dock, state, writes) = dock(false)
        dock.engage()
        XCTAssertTrue(state())
        dock.engage()
        dock.restore()
        XCTAssertFalse(state())
        XCTAssertEqual(writes(), [true, false])
        dock.restore()
        XCTAssertEqual(writes(), [true, false], "nothing more once put back")
    }

    func testNeverTouchesADockThatAlreadyHid() {
        let (dock, state, writes) = dock(true)
        dock.engage()
        dock.restore()
        XCTAssertTrue(state())
        XCTAssertEqual(writes(), [])
    }

    func testLeavesADockThePlayerShowedAgain() {
        var state = false
        var writes: [Bool] = []
        let marker = UserDefaults(suiteName: "dock-test-\(UUID().uuidString)")!
        let dock = DockAutohide(isOn: { state }, apply: { state = $0; writes.append($0) }, marker: marker)
        dock.engage()
        state = false // the player turned autohide off in System Settings meanwhile
        dock.restore()
        XCTAssertEqual(writes, [true])
    }

    func testACrashIsPutRightAtTheNextLaunch() {
        var state = false
        let suite = "dock-test-\(UUID().uuidString)"
        DockAutohide(isOn: { state }, apply: { state = $0 }, marker: UserDefaults(suiteName: suite)!).engage()
        // A new process reads the same marker.
        DockAutohide(isOn: { state }, apply: { state = $0 }, marker: UserDefaults(suiteName: suite)!).restore()
        XCTAssertFalse(state)
    }
}

final class VolumeStepTests: XCTestCase {
    func testSixteenStepsClamped() {
        XCTAssertEqual(VolumeStep.next(0.5, by: 1), 9 / 16)
        XCTAssertEqual(VolumeStep.next(0.51, by: -1), 7 / 16, "an odd level lands on the nearest step first")
        XCTAssertEqual(VolumeStep.next(1, by: 1), 1)
        XCTAssertEqual(VolumeStep.next(0, by: -1), 0)
    }

    func testTheQuickMenuTurnsVolumeWithUpAndDown() {
        XCTAssertEqual(DesktopControls.commands(for: .step(.up, fromStick: false), layer: .quickMenu, mode: .focus),
                       [.changeVolume(1)])
        XCTAssertEqual(DesktopControls.commands(for: .step(.down, fromStick: true), layer: .quickMenu, mode: .focus),
                       [.changeVolume(-1)])
        XCTAssertEqual(DesktopControls.commands(for: .step(.up, fromStick: false), layer: .toolMenu, mode: .focus),
                       [.menuMove(.up)])
    }
}
