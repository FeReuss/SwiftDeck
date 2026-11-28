import Foundation

/// The tools of the Menu strip.
public enum DesktopTool: String, CaseIterable, Sendable {
    case keyboard, search, edit, switchApp, pointerMode, hints, split, swapPane, swapSides, rotateSplit, unsplit, home,
         closeApp

    public var title: String {
        switch self {
        case .keyboard: return L10n.text("Keyboard")
        case .search: return L10n.text("Search in app")
        case .edit: return L10n.text("Edit")
        case .switchApp: return L10n.text("Switch app")
        case .pointerMode: return L10n.text("Focus or cursor")
        case .hints: return L10n.text("Button hints")
        case .split: return L10n.text("Split screen")
        case .swapPane: return L10n.text("Switch pane")
        case .swapSides: return L10n.text("Swap sides")
        case .rotateSplit: return L10n.text("Rotate split")
        case .unsplit: return L10n.text("End split")
        case .home: return L10n.text("Home")
        case .closeApp: return L10n.text("Close app")
        }
    }

    /// Fixed places, so the hand learns them: split tools appear only while two apps share the screen.
    public static func tools(split: Bool) -> [DesktopTool] {
        split ? [.keyboard, .search, .edit, .switchApp, .swapPane, .swapSides, .rotateSplit, .unsplit, .pointerMode, .hints,
                 .home, .closeApp]
            : [.keyboard, .search, .edit, .switchApp, .split, .pointerMode, .hints, .home, .closeApp]
    }
}

/// Edits of the RT strip: each is the app's own menu item when it has one, else its standard shortcut.
public enum EditTool: String, CaseIterable, Sendable {
    case copy, cut, paste, selectAll, undo, redo

    public var title: String {
        switch self {
        case .copy: return L10n.text("Copy")
        case .cut: return L10n.text("Cut")
        case .paste: return L10n.text("Paste")
        case .selectAll: return L10n.text("Select all")
        case .undo: return L10n.text("Undo")
        case .redo: return L10n.text("Redo")
        }
    }

    public var chord: KeyChord {
        switch self {
        case .copy: return KeyChord(.letter("c"), command: true)
        case .cut: return KeyChord(.letter("x"), command: true)
        case .paste: return KeyChord(.letter("v"), command: true)
        case .selectAll: return KeyChord(.letter("a"), command: true)
        case .undo: return KeyChord(.letter("z"), command: true)
        case .redo: return KeyChord(.letter("z"), command: true, shift: true)
        }
    }
}

/// The quick menu (Home): the open apps, newest first, to switch to, then the home, closing the app in front and
/// putting the Mac to sleep, so the couch never needs the keyboard.
public enum QuickMenuItem: Hashable, Sendable {
    /// An open app, by process identifier.
    case app(Int32)
    case home
    case close
    case sleep

    /// Closing and sleeping ask for a second A: a game closed by mistake loses what was not saved.
    public var needsConfirmation: Bool { self == .close || self == .sleep }
}

/// A strip of items, as Zelda's quick select: one row, left and right move along it (clamped), and an item that
/// needs a second A (closing) is armed by the first.
public struct DesktopMenu<Item: Hashable & Sendable>: Equatable, Sendable {
    public let items: [Item]
    public private(set) var index: Int
    /// The item waiting for a second A.
    public private(set) var armed: Item?

    public init(items: [Item], index: Int = 0) {
        self.items = items
        self.index = items.isEmpty ? 0 : min(max(index, 0), items.count - 1)
    }

    public var selected: Item? { items.indices.contains(index) ? items[index] : nil }

    /// Left and right move; up and down do nothing on one row. True when it moved.
    @discardableResult
    public mutating func move(_ direction: MoveDirection) -> Bool {
        guard direction == .left || direction == .right, !items.isEmpty else { return false }
        let next = min(max(index + (direction == .left ? -1 : 1), 0), items.count - 1)
        guard next != index else { return false }
        index = next
        armed = nil
        return true
    }

    /// A on the selection: the item to run, or nil when it only got armed (it needs a second A).
    public mutating func choose(needsConfirmation: (Item) -> Bool) -> Item? {
        guard let item = selected else { return nil }
        if needsConfirmation(item), armed != item {
            armed = item
            return nil
        }
        armed = nil
        return item
    }
}

/// The Mac's output volume in sixteen steps, as its volume keys move it.
public enum VolumeStep {
    public static let steps: Float = 16

    /// The volume after `delta` steps from `current` (0…1), landing on a step and clamped.
    public static func next(_ current: Float, by delta: Int) -> Float {
        let step = (current * steps).rounded() + Float(delta)
        return min(max(step, 0), steps) / steps
    }
}

public enum AppSwitcher {
    /// The open apps for the quick menu: the one in front first, then the others by the time they were last in
    /// front (newest first), then those never seen in front in the order given.
    public static func order(open: [Int32], lastActive: [Int32: TimeInterval], front: Int32?) -> [Int32] {
        let rest = open.filter { $0 != front }.enumerated().sorted { lhs, rhs in
            let (left, right) = (lastActive[lhs.element], lastActive[rhs.element])
            switch (left, right) {
            case let (l?, r?): return l > r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.offset < rhs.offset
            }
        }.map(\.element)
        return (front.map { open.contains($0) ? [$0] : [] } ?? []) + rest
    }

    /// The quick menu: the open apps, the home, and closing the app in front. It opens on the app used before the
    /// one in front, as Command-Tab does, so one press of A switches back.
    public static func menu(apps: [Int32], canClose: Bool) -> DesktopMenu<QuickMenuItem> {
        let items = apps.map(QuickMenuItem.app) + [.home] + (canClose ? [.close] : []) + [.sleep]
        return DesktopMenu(items: items, index: apps.count > 1 ? 1 : (apps.isEmpty ? 0 : apps.count))
    }
}

/// A grid of items (the split picker's apps): the stick and the pad move a cell at a time, clamped; the shoulders
/// jump to the first item of the next or previous initial letter (`LetterJump`).
public struct DesktopGrid<Item: Hashable & Sendable>: Equatable, Sendable {
    public let items: [Item]
    /// The names the letter jump reads, one per item.
    public let names: [String]
    public let columns: Int
    public private(set) var index = 0

    public init(items: [Item], names: [String], columns: Int) {
        precondition(items.count == names.count, "one name per item")
        self.items = items
        self.names = names
        self.columns = max(columns, 1)
    }

    public var selected: Item? { items.indices.contains(index) ? items[index] : nil }

    /// Left and right stop at the row's ends; up and down keep the column and stop at the first and last rows
    /// (down onto a shorter last row lands on its last item).
    @discardableResult
    public mutating func move(_ direction: MoveDirection) -> Bool {
        guard !items.isEmpty else { return false }
        let column = index % columns
        var next = index
        switch direction {
        case .left: if column > 0 { next -= 1 }
        case .right: if column < columns - 1 { next = min(index + 1, items.count - 1) }
        case .up: if index >= columns { next -= columns }
        case .down:
            if (index / columns) < (items.count - 1) / columns { next = min(index + columns, items.count - 1) }
        }
        guard next != index else { return false }
        index = next
        return true
    }

    @discardableResult
    public mutating func jump(forward: Bool) -> Bool {
        let target = LetterJump.target(in: names, from: index, forward: forward)
        guard target != index else { return false }
        index = target
        return true
    }
}
