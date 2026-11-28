import Foundation

/// A key of the on-screen keyboard.
public enum KeyboardKey: Hashable, Sendable {
    case character(String)
    case shift, symbols, space, delete, returnKey, caretLeft, caretRight, hide

    /// Width in key units; the rows are 10–11 units wide.
    public var width: Double {
        switch self {
        case .space: return 4
        case .returnKey, .symbols: return 1.5
        case .shift, .delete: return 1.5
        default: return 1
        }
    }
}

/// What pressing a key does to the field it types into.
public enum KeyboardOutput: Equatable, Sendable {
    case text(String)
    case delete
    case returnKey
    case caret(MoveDirection)
    case hide
    /// Shift or the symbols page changed; nothing is typed.
    case none
}

/// The on-screen keyboard: two pages (letters, symbols), a one-shot Shift, and a focus that moves key by key.
/// Up and down go to the key of the next row nearest the current key's centre, so wide keys (Space) are reached
/// from every column; left and right wrap around the row.
public struct OnScreenKeyboard: Equatable, Sendable {
    public private(set) var symbols = false
    public private(set) var shifted = false
    public private(set) var row = 1
    public private(set) var column = 0

    public init() {}

    public var rows: [[KeyboardKey]] { symbols ? Self.symbolRows : Self.letterRows }

    public var focusedKey: KeyboardKey { rows[row][min(column, rows[row].count - 1)] }

    /// The label a key shows now (letters follow Shift).
    public func label(for key: KeyboardKey) -> String {
        switch key {
        case .character(let text): return shifted ? text.uppercased() : text
        default: return ""
        }
    }

    public mutating func move(_ direction: MoveDirection) {
        switch direction {
        case .left, .right:
            let count = rows[row].count
            column = (column + (direction == .left ? count - 1 : 1)) % count
        case .up, .down:
            let next = row + (direction == .up ? -1 : 1)
            guard rows.indices.contains(next) else { return }
            let centre = Self.centre(of: column, in: rows[row])
            column = rows[next].indices.min { abs(Self.centre(of: $0, in: rows[next]) - centre)
                < abs(Self.centre(of: $1, in: rows[next]) - centre) } ?? 0
            row = next
        }
    }

    /// Types the focused key.
    public mutating func press() -> KeyboardOutput { press(focusedKey) }

    public mutating func press(_ key: KeyboardKey) -> KeyboardOutput {
        switch key {
        case .character(let text):
            let typed = shifted ? text.uppercased() : text
            shifted = false
            return .text(typed)
        case .space: return .text(" ")
        case .delete: return .delete
        case .returnKey: return .returnKey
        case .caretLeft: return .caret(.left)
        case .caretRight: return .caret(.right)
        case .hide: return .hide
        case .shift:
            shifted.toggle()
            return .none
        case .symbols:
            toggleSymbols()
            return .none
        }
    }

    public mutating func toggleShift() { shifted.toggle() }

    /// Switches page, keeping the focus on the same row and the nearest column.
    public mutating func toggleSymbols() {
        let centre = Self.centre(of: column, in: rows[row])
        symbols.toggle()
        column = rows[row].indices.min { abs(Self.centre(of: $0, in: rows[row]) - centre)
            < abs(Self.centre(of: $1, in: rows[row]) - centre) } ?? 0
    }

    /// The centre of a key along its row, in key units.
    static func centre(of index: Int, in row: [KeyboardKey]) -> Double {
        let clamped = min(index, row.count - 1)
        return row.prefix(clamped).reduce(0) { $0 + $1.width } + row[clamped].width / 2
    }

    private static func characters(_ text: String) -> [KeyboardKey] { text.map { .character(String($0)) } }

    // Spanish-friendly QWERTY: ñ on the letters page, accents and inverted marks on the symbols page.
    static let letterRows: [[KeyboardKey]] = [
        characters("1234567890"),
        characters("qwertyuiop"),
        characters("asdfghjklñ"),
        [.shift] + characters("zxcvbnm,.") + [.delete],
        [.symbols, .character("@"), .space, .character("-"), .caretLeft, .caretRight, .returnKey],
    ]

    static let symbolRows: [[KeyboardKey]] = [
        characters("1234567890"),
        characters("!?¿¡#$%&*/"),
        characters("áéíóúü()\"'"),
        [.shift] + characters(":;_+=<>[]") + [.delete],
        [.symbols, .character("@"), .space, .character(".com"), .caretLeft, .caretRight, .returnKey],
    ]
}

extension KeyboardOutput {
    /// Applies the key to a text the keyboard edits itself (a search field of Arcane's). Caret keys and Hide
    /// change nothing here. True when the key was Return.
    @discardableResult
    public func apply(to text: inout String) -> Bool {
        switch self {
        case .text(let typed): text += typed
        case .delete: if !text.isEmpty { text.removeLast() }
        case .returnKey: return true
        case .caret, .hide, .none: break
        }
        return false
    }
}
