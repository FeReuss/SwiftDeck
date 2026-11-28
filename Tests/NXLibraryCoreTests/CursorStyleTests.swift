import CoreGraphics
import XCTest
@testable import NXLibraryCore

final class CursorStyleTests: XCTestCase {
    func testDefaultsDrawABlackArrowWithAWhiteOutline() {
        let style = CursorStyle()
        XCTAssertEqual(style.size, .medium)
        XCTAssertEqual(style.fill, .black)
        XCTAssertEqual(style.outlineColor, .white)
        XCTAssertNotEqual(style.outline, .none)
        XCTAssertEqual(style.scale, 1)
    }

    func testEachLineStepsItsOwnValueAndWraps() {
        var style = CursorStyle()
        style.step(.size, by: 1)
        XCTAssertEqual(style.size, .large)
        style.step(.size, by: 2)
        XCTAssertEqual(style.size, .small)
        style.step(.glowColor, by: -1)
        XCTAssertEqual(style.glowColor, CursorStyle.Swatch.allCases.last)
        style.step(.outline, by: -2)
        XCTAssertEqual(style.outline, .none)
        XCTAssertEqual(style.fill, .black)
        XCTAssertEqual(style.title(of: .outline), "None")
        XCTAssertEqual(style.title(of: .fill), "Black")
    }

    func testOnlyTheColourLinesHaveASwatch() {
        let style = CursorStyle()
        let coloured = CursorStyle.Property.allCases.filter { $0.swatch(in: style) != nil }
        XCTAssertEqual(coloured, [.fill, .leftClick, .rightClick, .outlineColor, .glowColor])
        XCTAssertNil(CursorStyle.Swatch.theme.rgb)
        XCTAssertTrue(CursorStyle.Swatch.allCases.filter { $0 != .theme }.allSatisfy { $0.rgb != nil })
    }

    func testTheHeldButtonColoursTheBody() {
        var style = CursorStyle()
        style.leftClick = .green
        style.rightClick = .pink
        XCTAssertEqual(style.body(pressed: nil), .black)
        XCTAssertEqual(style.body(pressed: .left), .green)
        XCTAssertEqual(style.body(pressed: .right), .pink)
        XCTAssertEqual(style.body(pressed: .middle), .black)
    }

    func testDecodingKeepsWhatItKnowsAndDefaultsTheRest() throws {
        let json = #"{"size":"extraLarge","fill":"plaid","glow":"strong"}"#
        let style = try JSONDecoder().decode(CursorStyle.self, from: Data(json.utf8))
        XCTAssertEqual(style.size, .extraLarge)
        XCTAssertEqual(style.glow, .strong)
        XCTAssertEqual(style.fill, CursorStyle().fill)
        XCTAssertEqual(style.outlineColor, CursorStyle().outlineColor)
    }

    func testSettingsRoundTripTheStyleAndOlderFilesGetTheDefault() throws {
        var settings = AppSettings()
        settings.tvCursorStyle.size = .large
        settings.tvCursorStyle.rightClick = .teal
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data).tvCursorStyle, settings.tvCursorStyle)

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["tvCursorStyle"] = nil
        let older = try JSONSerialization.data(withJSONObject: object)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: older).tvCursorStyle, CursorStyle())
    }

    func testTheResetOfTVModePutsTheCursorBack() {
        var settings = AppSettings()
        settings.tvCursorStyle.size = .small
        XCTAssertEqual(SettingsReset.resetShared(.tvMode, in: settings).tvCursorStyle, CursorStyle())
    }

    func testTheArrowIsAsTallAsItsSizeWithItsTipAtTheOrigin() {
        for size in CursorStyle.Size.allCases {
            let points = CursorArrowGeometry.outline(height: size.height, arcSteps: 60)
            XCTAssertEqual(points.first, .zero)
            let bounds = CursorArrowGeometry.bounds(height: size.height)
            XCTAssertEqual(bounds.minX, 0, accuracy: 0.001)
            XCTAssertEqual(bounds.minY, 0, accuracy: 0.001)
            XCTAssertEqual(bounds.maxY, size.height, accuracy: size.height * 0.002)
        }
    }

    func testTheArrowIsSymmetricAboutItsAxisAndItsLeftEdgeStandsUpright() {
        let points = CursorArrowGeometry.outline(height: 60)
        // The wings: the second point and the last one; the left one sits right under the tip.
        let right = points[1], left = points[points.count - 1]
        XCTAssertEqual(left.x, 0, accuracy: 0.001)
        XCTAssertEqual(hypot(right.x, right.y), hypot(left.x, left.y), accuracy: 0.001)
        // Every point has a mirror image across the axis (the bisector of the tip).
        let half = 22 * CGFloat.pi / 180
        let axis = CGPoint(x: sin(half), y: cos(half))
        for point in points {
            let along = point.x * axis.x + point.y * axis.y
            let mirror = CGPoint(x: 2 * along * axis.x - point.x, y: 2 * along * axis.y - point.y)
            XCTAssertTrue(points.contains { hypot($0.x - mirror.x, $0.y - mirror.y) < 0.001 }, "\(point)")
        }
    }
}
