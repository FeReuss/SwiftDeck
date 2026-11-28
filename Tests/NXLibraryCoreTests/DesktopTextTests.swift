import XCTest
@testable import NXLibraryCore

/// TV mode's on-screen keyboard and in-app search.
final class DesktopTextTests: XCTestCase {
    func testTypingWithShiftOnce() {
        var keyboard = OnScreenKeyboard()
        XCTAssertEqual(keyboard.focusedKey, .character("q"))
        keyboard.toggleShift()
        XCTAssertEqual(keyboard.label(for: .character("q")), "Q")
        XCTAssertEqual(keyboard.press(), .text("Q"))
        XCTAssertEqual(keyboard.press(), .text("q"), "Shift lasts one letter")
    }

    func testRowsWrapSidewaysAndUpDownFindTheNearestKey() {
        var keyboard = OnScreenKeyboard()
        keyboard.move(.left)
        XCTAssertEqual(keyboard.focusedKey, .character("p"), "left from the first key wraps to the last")
        keyboard.move(.right)
        XCTAssertEqual(keyboard.focusedKey, .character("q"))
        // From "g" (centre of the third row) down twice lands on Space, the wide key under it.
        keyboard.move(.down)
        for _ in 0..<4 { keyboard.move(.right) }
        XCTAssertEqual(keyboard.focusedKey, .character("g"))
        keyboard.move(.down)
        keyboard.move(.down)
        XCTAssertEqual(keyboard.focusedKey, .space)
        XCTAssertEqual(keyboard.press(), .text(" "))
        keyboard.move(.up)
        keyboard.move(.up)
        keyboard.move(.up)
        keyboard.move(.up)
        keyboard.move(.up)
        XCTAssertEqual(keyboard.row, 0, "up stops at the number row")
    }

    func testSymbolsPage() {
        var keyboard = OnScreenKeyboard()
        keyboard.toggleSymbols()
        XCTAssertTrue(keyboard.symbols)
        XCTAssertEqual(keyboard.press(), .text("!"))
        XCTAssertEqual(keyboard.press(.symbols), .none)
        XCTAssertFalse(keyboard.symbols)
    }

    func testOutputEditsAText() {
        var text = "ab"
        XCTAssertFalse(KeyboardOutput.text("c").apply(to: &text))
        KeyboardOutput.delete.apply(to: &text)
        KeyboardOutput.delete.apply(to: &text)
        XCTAssertEqual(text, "a")
        XCTAssertTrue(KeyboardOutput.returnKey.apply(to: &text))
        var empty = ""
        KeyboardOutput.delete.apply(to: &empty)
        XCTAssertEqual(empty, "")
    }

    private let commands = [
        AppCommand(id: 0, title: "New Window", path: ["File"], shortcut: "⌘N", enabled: true),
        AppCommand(id: 1, title: "New Private Window", path: ["File"], shortcut: "⇧⌘N", enabled: true),
        AppCommand(id: 2, title: "Reopen Closed Window", path: ["History"], shortcut: nil, enabled: true),
        AppCommand(id: 3, title: "Exportar como PDF…", path: ["Archivo"], shortcut: nil, enabled: true),
        AppCommand(id: 4, title: "Window Disabled", path: ["Window"], shortcut: nil, enabled: false),
    ]

    func testRankingPrefersPrefixesAndIgnoresAccentsAndDisabledItems() {
        XCTAssertEqual(AppCommandSearch.rank("new", in: commands).map(\.id), [0, 1, 2],
                       "prefixes first, then the letters in order (reopeN closEd Window)")
        XCTAssertEqual(AppCommandSearch.rank("window", in: commands).map(\.id), [0, 1, 2])
        XCTAssertEqual(AppCommandSearch.rank("exportar como pdf", in: commands).map(\.id), [3])
        XCTAssertEqual(AppCommandSearch.rank("EXPORTAR", in: commands).map(\.id), [3])
        XCTAssertEqual(AppCommandSearch.rank("pdf", in: commands).map(\.id), [3])
        XCTAssertEqual(AppCommandSearch.rank("nw", in: commands).prefix(2).map(\.id), [0, 1],
                       "letters in order still match, in menu order")
        XCTAssertTrue(AppCommandSearch.rank("", in: commands).isEmpty)
    }

    func testResultsLeadWithFindInPage() {
        XCTAssertEqual(AppCommandSearch.results("new", commands: commands).first, .findInPage("new"))
        XCTAssertTrue(AppCommandSearch.results("  ", commands: commands).isEmpty)
    }

    func testShortcutText() {
        XCTAssertEqual(AppCommandSearch.shortcutText(character: "n", modifiers: 0), "⌘N")
        XCTAssertEqual(AppCommandSearch.shortcutText(character: "n", modifiers: 1), "⇧⌘N")
        XCTAssertEqual(AppCommandSearch.shortcutText(character: "t", modifiers: 4 | 8), "⌃T")
        XCTAssertNil(AppCommandSearch.shortcutText(character: nil, modifiers: 0))
    }

    func testSearchStateMovesBetweenKeyboardAndResults() {
        var search = AppSearchState()
        search.type(.text("new"), commands: commands)
        XCTAssertEqual(search.results.count, 4, "find in page, then three commands")
        XCTAssertNil(search.resultIndex)
        // The keyboard opens on its second row: up once reaches the number row, up again the last result.
        search.move(.up)
        XCTAssertNil(search.resultIndex)
        search.move(.up)
        XCTAssertEqual(search.resultIndex, 3)
        search.move(.up)
        XCTAssertEqual(search.activate(commands: commands), .command(commands[1]))
        search.move(.down)
        search.move(.down)
        XCTAssertNil(search.resultIndex, "down from the last result returns to the keyboard")
        XCTAssertEqual(search.type(.returnKey, commands: commands), .findInPage("new"))
    }
}
