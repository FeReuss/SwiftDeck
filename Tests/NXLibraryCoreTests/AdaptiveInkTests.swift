import CoreGraphics
import XCTest
@testable import NXLibraryCore

final class AdaptiveInkTests: XCTestCase {
    func testPrimaryTextTakesTheExtremeWithMoreContrast() {
        XCTAssertEqual(AdaptiveInk.gray(on: AdaptiveInk.luminance(gray: 0.95), emphasis: 1), 0)
        XCTAssertEqual(AdaptiveInk.gray(on: AdaptiveInk.luminance(gray: 0.05), emphasis: 1), 1)
        XCTAssertEqual(AdaptiveInk.gray(on: 0.4, emphasis: 1), 0, "a mid-light picture reads best in black")
        XCTAssertEqual(AdaptiveInk.gray(on: 0.1, emphasis: 1), 1)
    }

    func testSecondaryTextKeepsItsPlaceInTheHierarchy() {
        let dark = AdaptiveInk.luminance(gray: 0.05)
        let primary = AdaptiveInk.gray(on: dark, emphasis: 1)
        let secondary = AdaptiveInk.gray(on: dark, emphasis: 0.75)
        let faint = AdaptiveInk.gray(on: dark, emphasis: 0.25)
        XCTAssertEqual(primary, 1)
        XCTAssertLessThan(secondary, primary, "a secondary label is a softer gray")
        XCTAssertLessThanOrEqual(faint, secondary)
        XCTAssertGreaterThanOrEqual(AdaptiveInk.contrast(AdaptiveInk.luminance(gray: secondary), dark), 4.5)
        XCTAssertTrue(AdaptiveInk.scale.contains(secondary), "always a gray of the fixed scale")
    }

    func testALabelHoldsItsGrayAtTheEdge() {
        // Around 0.18 white and black read about the same: the current one stays.
        XCTAssertEqual(AdaptiveInk.gray(on: 0.2, emphasis: 1, current: 1), 1)
        XCTAssertEqual(AdaptiveInk.gray(on: 0.16, emphasis: 1, current: 0), 0)
        // Far from it, the better side wins whatever the label had.
        XCTAssertEqual(AdaptiveInk.gray(on: 0.8, emphasis: 1, current: 1), 0)
        XCTAssertEqual(AdaptiveInk.gray(on: 0.01, emphasis: 1, current: 0), 1)
    }

    func testTheLabelsOwnGlyphsAreTakenOut() {
        // White glyphs over a black plate measure brighter than the plate; taken out, the plate is black again.
        let measured = 0.0 * (1 - AdaptiveInk.glyphCoverage) + 1 * AdaptiveInk.glyphCoverage
        XCTAssertEqual(AdaptiveInk.background(measured: measured, text: 1), 0, accuracy: 0.0001)
        XCTAssertEqual(AdaptiveInk.background(measured: 0.5, text: 0.5), 0.5, accuracy: 0.0001)
    }

    func testTheMapAveragesWhatIsUnderAFrame() {
        // A 4×2 picture at 8 points a pixel: the top row white, the bottom row black (drawn bottom-up).
        let white: [UInt8] = [255, 255, 255, 255], black: [UInt8] = [0, 0, 0, 255]
        let rgba = Array(repeating: black, count: 4).flatMap { $0 } + Array(repeating: white, count: 4).flatMap { $0 }
        let map = LuminanceMap(rgba: rgba, width: 4, height: 2, scale: 8, bottomUp: true)
        XCTAssertEqual(map.average(in: CGRect(x: 0, y: 0, width: 32, height: 8)) ?? -1, 1, accuracy: 0.001)
        XCTAssertEqual(map.average(in: CGRect(x: 0, y: 8, width: 32, height: 8)) ?? -1, 0, accuracy: 0.001)
        XCTAssertEqual(map.average(in: CGRect(x: 0, y: 4, width: 32, height: 8)) ?? -1, 0.5, accuracy: 0.001)
        XCTAssertNil(map.average(in: CGRect(x: 100, y: 100, width: 10, height: 10)), "off the picture")
    }

    func testWhatSwiftDeckDidNotDrawIsUnknown() {
        let clear: [UInt8] = [0, 0, 0, 0]
        let map = LuminanceMap(rgba: Array(repeating: clear, count: 4).flatMap { $0 }, width: 2, height: 2, scale: 8,
                               bottomUp: false)
        XCTAssertNil(map.average(in: CGRect(x: 0, y: 0, width: 16, height: 16)),
                     "over another app only SwiftDeck's own plates count")
    }

    func testTheSettingDefaultsOnAndResets() throws {
        var settings = AppSettings()
        XCTAssertTrue(settings.adaptiveTextContrast)
        settings.adaptiveTextContrast = false
        XCTAssertTrue(SettingsReset.resetShared(.look, in: settings).adaptiveTextContrast)
        let data = try JSONEncoder().encode(settings)
        XCTAssertFalse(try JSONDecoder().decode(AppSettings.self, from: data).adaptiveTextContrast)
    }
}

final class AdultFilterSourcesTests: XCTestCase {
    private func tags(_ url: URL?) -> [String] {
        let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return items.first { $0.name == "tags" }?.value?.split(separator: " ").map(String.init) ?? []
    }

    func testTheFilterIsOnUntilThePlayerTurnsItOff() throws {
        XCTAssertTrue(AppSettings().wallpaperSafeFilter)
        let data = try JSONEncoder().encode(AppSettings())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["wallpaperSafeFilter"] = nil
        XCTAssertTrue(try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: object))
            .wallpaperSafeFilter, "an older file keeps the filter on")
        object["wallpaperSafeFilter"] = "no"
        XCTAssertTrue(try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: object))
            .wallpaperSafeFilter, "anything but an explicit false keeps it on")
        var off = AppSettings()
        off.wallpaperSafeFilter = false
        XCTAssertTrue(SettingsReset.resetShared(.look, in: off).wallpaperSafeFilter)
    }

    func testEverySourceAsksForSafeItemsWithTheFilterOn() {
        let first = { (categories: [BackgroundCategory]) in categories[0] }
        XCTAssertTrue(tags(KonachanAPI.postsURL(first(KonachanAPI.categories), query: nil, page: 1)).contains("rating:safe"))
        XCTAssertTrue(tags(DanbooruLiveAPI.postsURL(first(DanbooruLiveAPI.categories), query: nil, page: 1)).contains("rating:g"))
        XCTAssertTrue(tags(DanbooruAPI.postsURL(first(DanbooruAPI.categories), query: nil, page: 1)).contains("rating:g"))
        let wallhaven = URLComponents(url: WallhavenAPI.searchURL(first(WallhavenAPI.categories), query: nil, page: 1)!,
                                      resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "purity" }?.value
        XCTAssertEqual(wallhaven, "100")
        // Off, no rating is asked for.
        XCTAssertFalse(tags(KonachanAPI.postsURL(first(KonachanAPI.categories), query: nil, page: 1, safe: false))
            .contains { $0.hasPrefix("rating:") })
        XCTAssertFalse(tags(DanbooruLiveAPI.postsURL(first(DanbooruLiveAPI.categories), query: nil, page: 1, safe: false))
            .contains { $0.hasPrefix("rating:") })
    }

    func testASearchCannotLoosenTheFilter() {
        let search = KonachanAPI.categories.first(where: \.isSearch)!
        let typed = tags(KonachanAPI.postsURL(search, query: "rating:explicit", page: 1))
        XCTAssertTrue(typed.contains("rating:safe"))
        XCTAssertFalse(typed.contains("rating:explicit"), "the colon goes: a metatag becomes a plain word")
        XCTAssertNil(KonachanAPI.postsURL(search, query: "  ", page: 1))
        let live = DanbooruLiveAPI.categories.first(where: \.isSearch)!
        XCTAssertTrue(tags(DanbooruLiveAPI.postsURL(live, query: "rating:e", page: 1)).contains("rating:g"))
    }

    func testKonachanKeepsLandscapeWallpapersOfEverySizeAndChecksTheRating() throws {
        let json = """
        [{"id": 1, "tags": "landscape sky", "author": "uploader", "rating": "s", "width": 1920, "height": 1080,
          "file_url": "https://konachan.com/image/a/Konachan.com%20-%201.jpg", "sample_url": "https://konachan.com/sample/a.jpg"},
         {"id": 2, "tags": "girl", "rating": "e", "width": 5760, "height": 3240,
          "file_url": "https://konachan.com/image/b/Konachan.com%20-%202.png", "sample_url": "https://konachan.com/sample/b.jpg"},
         {"id": 3, "tags": "tall", "rating": "s", "width": 1200, "height": 1800,
          "file_url": "https://konachan.com/image/c/3.jpg", "sample_url": "https://konachan.com/sample/c.jpg"},
         {"id": 4, "tags": "small", "rating": "s", "width": 1024, "height": 576,
          "file_url": "https://konachan.com/image/d/4.jpg", "sample_url": "https://konachan.com/sample/d.jpg"}]
        """
        let safe = try KonachanAPI.parsePosts(Data(json.utf8))
        XCTAssertEqual(safe.items.map(\.sourceID), ["1"], "explicit, portrait and too small are left out")
        XCTAssertEqual(safe.items.first?.title, "Landscape")
        XCTAssertEqual(safe.items.first?.author, "uploader")
        XCTAssertEqual(safe.items.first?.pageURL.absoluteString, "https://konachan.com/post/show/1")
        XCTAssertEqual(safe.items.first?.thumbnailURL.absoluteString, "https://konachan.com/sample/a.jpg")
        let all = try KonachanAPI.parsePosts(Data(json.utf8), safe: false)
        XCTAssertEqual(all.items.map(\.sourceID), ["1", "2"])
        XCTAssertEqual(ResolutionBadge.label(width: 5760, height: 3240), "5K")
        XCTAssertEqual(ResolutionBadge.label(width: 1280, height: 720), "HD")
    }

    func testDanbooruLiveKeepsShortLandscapeMP4sAndChecksTheRating() throws {
        let json = """
        [{"id": 10, "rating": "g", "image_width": 1920, "image_height": 1080, "file_ext": "mp4", "file_size": 9000000,
          "file_url": "https://cdn.donmai.us/original/a.mp4", "preview_file_url": "https://cdn.donmai.us/180x180/a.jpg",
          "tag_string_artist": "some_artist", "tag_string_copyright": "original",
          "media_asset": {"duration": 20.5, "variants": [{"type": "720x720", "url": "https://cdn.donmai.us/720x720/a.webp"}]}},
         {"id": 11, "rating": "e", "image_width": 2560, "image_height": 1440, "file_ext": "mp4", "file_size": 30000000,
          "file_url": "https://cdn.donmai.us/original/b.mp4", "preview_file_url": "https://cdn.donmai.us/180x180/b.jpg",
          "media_asset": {"duration": 60}},
         {"id": 12, "rating": "g", "image_width": 1920, "image_height": 1080, "file_ext": "webm", "file_size": 5000000,
          "file_url": "https://cdn.donmai.us/original/c.webm", "preview_file_url": "https://cdn.donmai.us/180x180/c.jpg"},
         {"id": 13, "rating": "g", "image_width": 1080, "image_height": 1920, "file_ext": "mp4", "file_size": 5000000,
          "file_url": "https://cdn.donmai.us/original/d.mp4", "preview_file_url": "https://cdn.donmai.us/180x180/d.jpg"},
         {"id": 14, "rating": "g", "image_width": 1920, "image_height": 1080, "file_ext": "mp4", "file_size": 9000000,
          "file_url": "https://cdn.donmai.us/original/e.mp4", "preview_file_url": "https://cdn.donmai.us/180x180/e.jpg",
          "media_asset": {"duration": 240}}]
        """
        let safe = try DanbooruLiveAPI.parsePosts(Data(json.utf8))
        XCTAssertEqual(safe.items.map(\.sourceID), ["10"], "explicit, WebM, portrait and too long are left out")
        let item = try XCTUnwrap(safe.items.first)
        XCTAssertEqual(item.kind, .video)
        XCTAssertEqual(item.thumbnailURL.absoluteString, "https://cdn.donmai.us/720x720/a.webp")
        XCTAssertEqual(item.previewURL, item.fileURL, "a small file plays before the download")
        XCTAssertEqual(item.author, "some artist")
        let all = try DanbooruLiveAPI.parsePosts(Data(json.utf8), safe: false)
        XCTAssertEqual(all.items.map(\.sourceID), ["10", "11"])
        XCTAssertNil(all.items.last?.previewURL, "a large file waits for the download")
        XCTAssertEqual(BackgroundSourceID.danbooruLive.kind, .video)
        XCTAssertEqual(BackgroundSourceID.konachan.kind, .image)
    }
}
