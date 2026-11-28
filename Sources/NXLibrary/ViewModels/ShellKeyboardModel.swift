import AppKit
import NXLibraryCore
import SwiftUI

/// TV mode's on-screen keyboard over SwiftDeck's own screens. It types into the text field that has the keyboard
/// focus through AppKit's text system (a one-line field's field editor, or a text editor's view), as the overlay's
/// keyboard types into an app. It opens by itself when a field takes the focus with a controller connected
/// (Settings → TV mode → Keyboard on text fields) and with View on a focused field; it closes with Back or View,
/// when the field loses the focus, and after Return on a one-line field. Screens that draw a keyboard of their own
/// (Find a game, the Settings search) mark themselves with `ownsKeyboard()` and keep theirs.
@MainActor
final class ShellKeyboardModel: ObservableObject {
    @Published private(set) var isOpen = false
    @Published private(set) var keyboard = OnScreenKeyboard()
    /// The field is in the window's lower half: the keyboard sits at the top so the field stays in sight.
    @Published private(set) var atTop = false

    /// Screens with a keyboard of their own on screen now.
    static var ownKeyboards = 0

    /// Whether it may open by itself: TV mode, a controller connected and the setting on.
    var opensByItself: () -> Bool = { false }
    /// A native menu or dialog holds the input: the keyboard stays out of it.
    var isBlocked: () -> Bool = { false }

    private weak var target: NSTextView?
    /// The field typed into: a one-line field's own control (one field editor serves every field of a window).
    private weak var targetField: AnyObject?
    /// The field the keyboard last closed on by hand, or submitted: it does not open by itself there again until
    /// the focus moves.
    private weak var settledField: AnyObject?
    private var timer: Timer?

    /// Watches the keyboard focus four times a second (AppKit announces no focus change of a field).
    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.watchFocus() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// A field of SwiftDeck's has the keyboard focus and no screen keyboard of its own is up.
    var canOpen: Bool { Self.focusedText != nil && Self.ownKeyboards == 0 && !isBlocked() }

    func open() {
        guard let text = Self.focusedText else { return }
        target = text
        targetField = Self.field(of: text)
        keyboard = OnScreenKeyboard()
        atTop = Self.isInLowerHalf(text)
        isOpen = true
        SoundEffectService.shared.play(.openPanel)
    }

    /// `byHand`: Back, View or Hide closed it, so it stays closed on this field.
    func close(byHand: Bool = true) {
        guard isOpen else { return }
        if byHand {
            settledField = targetField
            SoundEffectService.shared.play(.back)
        }
        isOpen = false
        target = nil
        targetField = nil
    }

    /// The controller while the keyboard is open: the same keys as the overlay's keyboard over an app (the symbols
    /// page is its ?123 key: SwiftDeck's screens get no L3). False for what the shell still handles (Home, Menu),
    /// after closing the keyboard.
    func handle(_ action: GamepadAction) -> Bool {
        let controller = GameControllerService.shared
        switch action {
        case .navigateUp: keyboard.move(.up)
        case .navigateDown: keyboard.move(.down)
        case .navigateLeft: keyboard.move(.left)
        case .navigateRight: keyboard.move(.right)
        case .confirm: type(keyboard.press())
        case .cancel: type(.delete)
        case .tabPrevious: type(.caret(.left))
        case .tabNext: type(.caret(.right))
        case .jumpToStart: keyboard.toggleShift()
        case .jumpToEnd: type(.returnKey)
        case .view, .viewHold:
            close()
            return true
        case .home, .menu, .menuHold:
            close()
            return false
        case _ where controller.isBack(action):
            close()
            return true
        case _ where controller.isContext(action): type(.text(" "))
        default: return true
        }
        if isOpen {
            SoundEffectService.shared.play(.focus)
            ControllerHaptics.shared.pulse()
        }
        return true
    }

    private func watchFocus() {
        let text = Self.focusedText
        if isOpen {
            // The focus left the field (a click elsewhere, the screen changed): the keyboard goes with it.
            if text.map(Self.field(of:)) !== targetField || Self.ownKeyboards > 0 || isBlocked() {
                close(byHand: false)
            }
            return
        }
        guard let text else {
            settledField = nil
            return
        }
        if let settled = settledField, settled !== Self.field(of: text) { settledField = nil }
        guard settledField == nil, opensByItself(), canOpen else { return }
        open()
    }

    private func type(_ output: KeyboardOutput) {
        guard let text = target, text.window != nil else { return close(byHand: false) }
        switch output {
        case .text(let typed): text.insertText(typed, replacementRange: NSRange(location: NSNotFound, length: 0))
        case .delete: text.deleteBackward(nil)
        case .caret(.left): text.moveLeft(nil)
        case .caret(.right): text.moveRight(nil)
        case .caret: break
        case .returnKey:
            guard text.isFieldEditor else { return text.insertNewline(nil) }
            // One line: Return submits the field (its own action), and the keyboard's work is done there.
            let field = targetField
            close(byHand: false)
            settledField = field
            text.insertNewline(nil)
        case .hide: close()
        case .none: break
        }
    }

    /// The text view typing goes to: the key window's first responder, when it is editable text of SwiftDeck's.
    private static var focusedText: NSTextView? {
        guard NSApp.isActive, let text = NSApp.keyWindow?.firstResponder as? NSTextView, text.isEditable else {
            return nil
        }
        return text
    }

    private static func field(of text: NSTextView) -> AnyObject {
        text.isFieldEditor ? ((text.delegate as? NSView) ?? text) : text
    }

    private static func isInLowerHalf(_ text: NSTextView) -> Bool {
        let view = (text.isFieldEditor ? text.delegate as? NSView : nil) ?? text.enclosingScrollView ?? text
        guard let window = view.window else { return false }
        // Window coordinates grow upwards: the lower half is below the middle.
        return view.convert(view.bounds, to: nil).midY < window.frame.height / 2
    }
}

extension View {
    /// A screen that draws a keyboard of its own: the shell's keyboard stays out while it shows.
    func ownsKeyboard() -> some View {
        onAppear { ShellKeyboardModel.ownKeyboards += 1 }
            .onDisappear { ShellKeyboardModel.ownKeyboards = max(ShellKeyboardModel.ownKeyboards - 1, 0) }
    }
}
