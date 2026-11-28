import Foundation

/// How the left stick drives an app: from control to control, or as a pointer.
public enum PointerMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case focus, cursor

    public var id: String { rawValue }
    public var toggled: PointerMode { self == .focus ? .cursor : .focus }

    public var title: String {
        switch self {
        case .focus: return L10n.text("Focus")
        case .cursor: return L10n.text("Cursor")
        }
    }
}

/// What TV mode draws over an app, top first. Each layer owns the controller while it is open.
public enum DesktopLayer: Equatable, Sendable {
    /// The app itself, with nothing of SwiftDeck's open over it.
    case app
    case keyboard
    /// Menu: the tools strip.
    case toolMenu
    /// RT: copy, cut, paste…
    case editMenu
    /// Home: the open apps (to switch), the home and closing; it opens over games too.
    case quickMenu
    case search
    /// The split's second app is being chosen, in a grid drawn over the free half of the screen.
    case picker
    /// A game is in front: the controller is the game's; only Home is SwiftDeck's.
    case passthrough

    /// The strips choose with left and right, A, and close with B or Back.
    public var isMenu: Bool { self == .toolMenu || self == .editMenu || self == .quickMenu }
}

/// A key that means the same on every keyboard layout: these are sent by virtual key code. Text goes as Unicode.
public enum DesktopKey: Equatable, Sendable {
    case left, right, up, down, escape, returnKey, tab, space, delete
    /// A letter for a Command shortcut (C, X, V, A, Z…), sent by its ANSI position when no menu item has it.
    case letter(Character)
}

public struct KeyChord: Equatable, Sendable {
    public var key: DesktopKey
    public var command = false
    public var shift = false
    public var option = false
    public var control = false

    public init(_ key: DesktopKey, command: Bool = false, shift: Bool = false, option: Bool = false,
                control: Bool = false) {
        self.key = key
        self.command = command
        self.shift = shift
        self.option = option
        self.control = control
    }
}

public enum MouseButton: Equatable, Sendable {
    case left, right, middle
}

/// What the session does. Produced only by `DesktopControls`, so the meaning of every button lives in one table.
public enum DesktopCommand: Equatable, Sendable {
    case key(KeyChord)
    /// A key that follows the Shift layer (LT held): arrows select while it is down.
    case arrow(MoveDirection)
    case mouse(MouseButton, down: Bool)
    case shiftLayer(Bool)
    case focusMove(MoveDirection)
    case focusActivate
    case focusContext
    case togglePointerMode
    case back
    case closeApp
    case goHome
    case openKeyboard
    case closeKeyboard
    case keyboardMove(MoveDirection)
    case keyboardPress
    case keyboardDelete
    case keyboardSpace
    case keyboardShift
    case keyboardSymbols
    case keyboardReturn
    case keyboardCaret(MoveDirection)
    case openToolMenu
    case openEditMenu
    case openQuickMenu
    case menuMove(MoveDirection)
    /// The quick menu's up and down: the Mac's volume, one step.
    case changeVolume(Int)
    case menuChoose
    case closeMenu
    case openSearch
    case closeSearch
    case searchMove(MoveDirection)
    case searchActivate
    case searchRunFirst
    /// A dialog's default button (Open, Choose, Save, OK): the dialog's own, else Return.
    case dialogConfirm
    /// A dialog's cancel button: the dialog's own, else Escape.
    case dialogCancel
    /// The split picker's shoulders: the first app of the next (or previous) initial letter.
    case letterJump(forward: Bool)
}

/// The button philosophy (docs/tv-mode/PLAN.md §3) as code: one event, in one layer, means one thing.
public enum DesktopControls {
    /// `dialog`: the app in front shows a dialog (a file picker, a Save sheet, an alert), whose buttons Menu and
    /// Back press.
    public static func commands(for event: DesktopInputEvent, layer: DesktopLayer,
                                mode: PointerMode, dialog: Bool = false) -> [DesktopCommand] {
        // Home is the same everywhere, games included: tap for the quick menu (or to close it), hold for the home.
        if event == .hold(.home) { return [.goHome] }
        if event == .chord { return [layer == .quickMenu ? .closeMenu : .openQuickMenu] }
        if event == .tap(.home) { return [layer == .quickMenu ? .closeMenu : .openQuickMenu] }
        // Hold Back (3 s) closes the app from any layer of an app (never in a game: Back is a game button there).
        if event == .hold(.back), layer != .passthrough { return [.closeApp] }
        switch layer {
        case .passthrough: return []
        case .app: return app(event, mode: mode, dialog: dialog)
        case .keyboard: return keyboard(event)
        case .picker: return picker(event)
        case .toolMenu, .editMenu, .quickMenu: return menu(event, layer: layer)
        case .search: return search(event)
        }
    }

    private static func app(_ event: DesktopInputEvent, mode: PointerMode, dialog: Bool) -> [DesktopCommand] {
        // A dialog's two answers, as a console's: Menu (Start, Options, +) accepts, Back cancels. The rest moves
        // through it as through any window.
        if dialog, event == .press(.menu) { return [.dialogConfirm] }
        if dialog, event == .tap(.back) { return [.dialogCancel] }
        let cursor = mode == .cursor
        switch event {
        case .press(.confirm): return [cursor ? .mouse(.left, down: true) : .focusActivate]
        case .release(.confirm, _): return cursor ? [.mouse(.left, down: false)] : []
        case .press(.context): return [cursor ? .mouse(.right, down: true) : .focusContext]
        case .release(.context, _): return cursor ? [.mouse(.right, down: false)] : []
        case .press(.touchpad): return [.mouse(.left, down: true)]
        case .release(.touchpad, _): return [.mouse(.left, down: false)]
        case .press(.rs): return [.mouse(.middle, down: true)]
        case .release(.rs, _): return [.mouse(.middle, down: false)]
        case .press(.cancel): return [.key(KeyChord(.escape))]
        case .tap(.back): return [.back]
        case .step(let direction, let fromStick):
            return [fromStick ? .focusMove(direction) : .arrow(direction)]
        case .press(.ls): return [.togglePointerMode]
        // With the pointer the shoulders are its buttons (L1 left, R1 right); otherwise they change tabs.
        case .press(.lb): return [cursor ? .mouse(.left, down: true) : .key(KeyChord(.tab, shift: true, control: true))]
        case .release(.lb, _): return cursor ? [.mouse(.left, down: false)] : []
        case .press(.rb): return [cursor ? .mouse(.right, down: true) : .key(KeyChord(.tab, control: true))]
        case .release(.rb, _): return cursor ? [.mouse(.right, down: false)] : []
        case .press(.lt): return [.shiftLayer(true)]
        case .release(.lt, _): return [.shiftLayer(false)]
        case .press(.rt): return [.openEditMenu]
        case .tap(.view): return [.openKeyboard]
        case .hold(.view): return [.openSearch]
        case .press(.menu): return [.openToolMenu]
        default: return []
        }
    }

    private static func keyboard(_ event: DesktopInputEvent) -> [DesktopCommand] {
        switch event {
        case .step(let direction, _): return [.keyboardMove(direction)]
        case .press(.confirm): return [.keyboardPress]
        case .press(.cancel): return [.keyboardDelete]
        case .press(.context): return [.keyboardSpace]
        case .tap(.back), .tap(.view): return [.closeKeyboard]
        case .press(.lb): return [.keyboardCaret(.left)]
        case .press(.rb): return [.keyboardCaret(.right)]
        case .press(.lt): return [.keyboardShift]
        case .press(.rt): return [.keyboardReturn]
        case .press(.ls): return [.keyboardSymbols]
        case .press(.touchpad): return [.mouse(.left, down: true)]
        case .release(.touchpad, _): return [.mouse(.left, down: false)]
        default: return []
        }
    }

    /// The strips (Zelda's quick select): left and right move, A chooses, B or Back close; the button that opened
    /// one closes it again.
    private static func menu(_ event: DesktopInputEvent, layer: DesktopLayer) -> [DesktopCommand] {
        switch event {
        case .step(.up, _) where layer == .quickMenu: return [.changeVolume(1)]
        case .step(.down, _) where layer == .quickMenu: return [.changeVolume(-1)]
        case .step(let direction, _): return [.menuMove(direction)]
        case .press(.confirm): return [.menuChoose]
        case .press(.cancel), .tap(.back): return [.closeMenu]
        case .press(.menu) where layer == .toolMenu: return [.closeMenu]
        case .press(.rt) where layer == .editMenu: return [.closeMenu]
        default: return []
        }
    }

    /// The split picker: a grid of apps, moved a cell at a time; A opens the app beside the other, B or Back
    /// return to the app alone; the shoulders jump by initial letter, as All apps does.
    private static func picker(_ event: DesktopInputEvent) -> [DesktopCommand] {
        switch event {
        case .step(let direction, _): return [.menuMove(direction)]
        case .press(.confirm): return [.menuChoose]
        case .press(.cancel), .tap(.back): return [.closeMenu]
        case .press(.lb): return [.letterJump(forward: false)]
        case .press(.rb): return [.letterJump(forward: true)]
        default: return []
        }
    }

    private static func search(_ event: DesktopInputEvent) -> [DesktopCommand] {
        switch event {
        case .step(let direction, _): return [.searchMove(direction)]
        case .press(.confirm): return [.searchActivate]
        case .press(.cancel): return [.keyboardDelete]
        case .press(.context): return [.keyboardSpace]
        case .tap(.back), .tap(.view), .hold(.view): return [.closeSearch]
        case .press(.lt): return [.keyboardShift]
        case .press(.ls): return [.keyboardSymbols]
        case .press(.rt), .press(.menu): return [.searchRunFirst]
        default: return []
        }
    }

    /// Whether the left stick steps (focus, keyboard, search, strips) or stays analog (the pointer).
    public static func leftStickSteps(layer: DesktopLayer, mode: PointerMode) -> Bool {
        switch layer {
        case .app: return mode == .focus
        case .keyboard, .search, .toolMenu, .editMenu, .quickMenu, .picker: return true
        case .passthrough: return false
        }
    }

    /// Whether the left stick moves the pointer in this layer.
    public static func leftStickPoints(layer: DesktopLayer, mode: PointerMode) -> Bool {
        layer == .app && mode == .cursor
    }

    /// The right stick scrolls the app, except under the quick menu (it can be over a game), in a game and while
    /// the split picker is open.
    public static func rightStickScrolls(layer: DesktopLayer) -> Bool {
        layer != .passthrough && layer != .quickMenu && layer != .picker
    }
}
