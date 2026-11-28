import Foundation

/// A command of the app in front: one item of its menu bar, read through Accessibility. TV mode hides the menu
/// bar, so the search reaches its commands instead.
public struct AppCommand: Identifiable, Equatable, Sendable {
    public let id: Int
    public let title: String
    /// The menus above it ("File", "Export").
    public let path: [String]
    public let shortcut: String?
    public let enabled: Bool

    public init(id: Int, title: String, path: [String], shortcut: String?, enabled: Bool) {
        self.id = id
        self.title = title
        self.path = path
        self.shortcut = shortcut
        self.enabled = enabled
    }
}

/// A result of the in-app search.
public enum AppSearchResult: Equatable, Sendable {
    /// Find the text in the app (⌘F, then the query).
    case findInPage(String)
    case command(AppCommand)
}

public enum AppCommandSearch {
    public static let limit = 8

    /// Find in page first (when there is text), then the enabled commands that match, best first.
    public static func results(_ query: String, commands: [AppCommand], limit: Int = limit) -> [AppSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        return [.findInPage(trimmed)] + rank(trimmed, in: commands, limit: limit - 1).map(AppSearchResult.command)
    }

    /// Enabled commands ranked by how well their title matches: whole prefix, then a word's prefix, then
    /// anywhere, then the letters in order. Accents and case are ignored. Equal scores keep menu order.
    public static func rank(_ query: String, in commands: [AppCommand], limit: Int = limit) -> [AppCommand] {
        let needle = fold(query)
        guard !needle.isEmpty else { return [] }
        return commands.enumerated()
            .compactMap { offset, command -> (Int, Int, AppCommand)? in
                guard command.enabled, let score = score(needle, fold(command.title)) else { return nil }
                return (score, offset, command)
            }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
            .prefix(limit)
            .map(\.2)
    }

    /// Lower is better; nil is no match.
    static func score(_ needle: String, _ title: String) -> Int? {
        if title.hasPrefix(needle) { return 0 }
        let words = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if words.contains(where: { $0.hasPrefix(needle) }) { return 1 }
        if title.contains(needle) { return 2 }
        var rest = Substring(title)
        for character in needle {
            guard let index = rest.firstIndex(of: character) else { return nil }
            rest = rest[rest.index(after: index)...]
        }
        return 3
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespaces)
    }

    /// A menu item's shortcut as the menu draws it ("⇧⌘N"), from `kAXMenuItemCmdChar` and
    /// `kAXMenuItemCmdModifiers` (bit 0 Shift, 1 Option, 2 Control, 3 no Command).
    public static func shortcutText(character: String?, modifiers: Int) -> String? {
        guard let character, !character.isEmpty else { return nil }
        var text = ""
        if modifiers & 4 != 0 { text += "⌃" }
        if modifiers & 2 != 0 { text += "⌥" }
        if modifiers & 1 != 0 { text += "⇧" }
        if modifiers & 8 == 0 { text += "⌘" }
        return text + character.uppercased()
    }
}

/// The in-app search: a query typed with the on-screen keyboard and the results above it. The focus is on the
/// keyboard or on a result; up from the keyboard's top row enters the results from the bottom, down from the
/// last result returns to the keyboard.
public struct AppSearchState: Equatable, Sendable {
    public var query = ""
    public var keyboard = OnScreenKeyboard()
    public private(set) var results: [AppSearchResult] = []
    /// Nil while the keyboard has the focus.
    public private(set) var resultIndex: Int?

    public init() {}

    public mutating func update(commands: [AppCommand]) {
        results = AppCommandSearch.results(query, commands: commands)
        if let index = resultIndex { resultIndex = results.isEmpty ? nil : min(index, results.count - 1) }
    }

    public mutating func move(_ direction: MoveDirection) {
        if let index = resultIndex {
            switch direction {
            case .up: resultIndex = max(0, index - 1)
            case .down: resultIndex = index + 1 < results.count ? index + 1 : nil
            case .left, .right: break
            }
        } else if direction == .up, keyboard.row == 0, !results.isEmpty {
            resultIndex = results.count - 1
        } else {
            keyboard.move(direction)
        }
    }

    /// A for the focused thing: the result to run, or nil after typing a key (Return runs the first result).
    public mutating func activate(commands: [AppCommand]) -> AppSearchResult? {
        if let index = resultIndex { return results.indices.contains(index) ? results[index] : nil }
        let output = keyboard.press()
        return type(output, commands: commands)
    }

    /// Applies a key typed from a shortcut button (Delete, Space) or the keyboard.
    @discardableResult
    public mutating func type(_ output: KeyboardOutput, commands: [AppCommand]) -> AppSearchResult? {
        let returned = output.apply(to: &query)
        update(commands: commands)
        return returned ? results.first : nil
    }
}
