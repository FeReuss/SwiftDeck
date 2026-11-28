import AppKit
import NXLibraryCore

/// What each controller command does over an app: the executor of `DesktopControls`' table.
extension DesktopSession {
    /// The layer the controller talks to now; nil while SwiftDeck itself is in front (its screens have their own
    /// input). The quick menu opens over games too.
    var inputLayer: DesktopLayer? {
        guard isEnabled else { return nil }
        guard isAppInFront else { return drivesOwnDialog ? .app : nil }
        if layer == .quickMenu { return .quickMenu }
        return isGameInFront ? .passthrough : layer
    }

    /// SwiftDeck is in front with one of its native dialogs open: the controller is a mouse there (no frame or
    /// tools are drawn over SwiftDeck itself).
    var drivesOwnDialog: Bool { !isAppInFront && isOwnDialogOpen() }

    /// The commands that need the frame drawn over an app; over SwiftDeck's own dialog they do nothing.
    private static func needsFrame(_ command: DesktopCommand) -> Bool {
        switch command {
        case .openToolMenu, .openEditMenu, .openQuickMenu, .openKeyboard, .openSearch, .back, .closeApp,
             .togglePointerMode, .focusMove, .focusActivate, .focusContext:
            return true
        default:
            return false
        }
    }

    /// One reading of the driver: its events, then the sticks and the touchpad.
    func process(_ events: [DesktopInputEvent], pad: DesktopPad, elapsed: TimeInterval) {
        guard isEnabled else { return }
        if !isAppInFront { syncOwnDialog() }
        guard let start = inputLayer else {
            // Over SwiftDeck's own screens only the touchpad is a pointer.
            touchpad(pad.touches)
            for event in events {
                if event == .press(.touchpad) { poster.mouse(.left, down: true) }
                if case .release(.touchpad, _) = event { poster.mouse(.left, down: false) }
            }
            return
        }
        let own = drivesOwnDialog
        // A dialog of SwiftDeck's own is driven as a mouse.
        let mode = own ? PointerMode.cursor : pointerMode
        for event in events {
            // An event can change the layer (Menu opens the strip): the next one goes to the new layer.
            for command in DesktopControls.commands(for: event, layer: inputLayer ?? start, mode: mode,
                                                    dialog: self.dialog != nil)
                where !(own && Self.needsFrame(command)) {
                run(command)
            }
        }
        guard let current = inputLayer, current != .passthrough else { return }
        if DesktopControls.leftStickPoints(layer: current, mode: mode) {
            let delta = PointerMotion.pointerDelta(pad.leftStick, speed: settings?.settings.tvPointerSpeed ?? .normal,
                                                   elapsed: elapsed)
            if delta != .zero {
                poster.movePointer(by: delta)
                revealPointer()
            }
        }
        if DesktopControls.rightStickScrolls(layer: current) {
            let scroll = PointerMotion.scrollDelta(pad.rightStick, elapsed: elapsed)
            if scroll != .zero {
                poster.scroll(by: scroll)
                navigator.invalidate()
                if focusRing != nil { navigator.clear() }
            }
        }
        if current != .quickMenu && current != .picker { touchpad(pad.touches, takesCursor: !own) }
        if pointerMode == .focus, pointerShownUntil > 0, ProcessInfo.processInfo.systemUptime > pointerShownUntil {
            pointerShownUntil = 0
            onPointer?(nil)
        }
    }

    /// One finger slides the pointer (showing it, without opening a tool); two fingers scroll. The slide is
    /// measured from where the pointer last moved, so a slow finger adds up and the sensor's jitter does not.
    /// `takesCursor`: over an app, a slide switches the app to Cursor mode, so A, L1 and R1 click where the
    /// finger put the pointer.
    private func touchpad(_ touches: [CGPoint], takesCursor: Bool = false) {
        guard let finger = touches.first else {
            touchAnchor = nil
            return
        }
        guard let anchor = touchAnchor else {
            touchAnchor = finger
            return
        }
        if hypot(finger.x - anchor.x, finger.y - anchor.y) >= 0.5 {
            // A second finger took the lead or the finger jumped: start again from here.
            touchAnchor = finger
            return
        }
        let sensitivity = settings?.settings.tvTouchpadSensitivity ?? .normal
        guard let delta = PointerMotion.touchDelta(from: anchor, to: finger, sensitivity: sensitivity) else { return }
        touchAnchor = finger
        if touches.count >= 2 {
            poster.scroll(by: CGVector(dx: delta.dx, dy: -delta.dy))
            navigator.invalidate()
        } else {
            if takesCursor, pointerMode == .focus { setPointerMode(.cursor, from: .touchpad) }
            poster.movePointer(by: delta)
            revealPointer()
        }
    }

    func run(_ command: DesktopCommand) {
        switch command {
        case .key(let chord): poster.key(chord)
        case .arrow(let direction): poster.key(KeyChord(Self.arrowKey(direction)))
        case .mouse(let button, let down):
            poster.mouse(button, down: down)
            // The pointer takes the button's colour while it is held (`CursorStyle`).
            if down {
                cursorLook.pressed = button
            } else if cursorLook.pressed == button {
                cursorLook.pressed = nil
            }
            revealPointer()
            if !down {
                // A click can open a menu or a window, which may bring macOS's pointer back.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    SystemCursor.reassert()
                }
            }
        case .shiftLayer(let on):
            poster.shiftHeld = on
            shiftHeld = on
        case .focusMove(let direction): navigator.move(direction)
        case .focusActivate:
            ControllerHaptics.shared.pulse(.choose)
            if navigator.focusFrame != nil {
                navigator.activate(poster: poster, mainHeight: NSScreen.screens.first?.frame.height ?? 0)
            } else {
                poster.mouse(.left, down: true)
                poster.mouse(.left, down: false)
            }
        case .focusContext:
            if navigator.focusFrame != nil {
                navigator.showMenu(poster: poster)
            } else {
                poster.mouse(.right, down: true)
                poster.mouse(.right, down: false)
            }
        case .togglePointerMode: togglePointerMode()
        case .back: back()
        case .closeApp: closeFrontApp()
        case .goHome: goHome()
        case .openKeyboard: openKeyboard(auto: false)
        case .closeKeyboard: closeLayer()
        case .keyboardMove(let direction):
            keyboard.move(direction)
            ControllerHaptics.shared.pulse()
        case .keyboardPress: type(keyboard.press())
        case .keyboardDelete: type(.delete)
        case .keyboardSpace: type(.text(" "))
        case .keyboardShift:
            if layer == .search { search.keyboard.toggleShift() } else { keyboard.toggleShift() }
        case .keyboardSymbols:
            if layer == .search { search.keyboard.toggleSymbols() } else { keyboard.toggleSymbols() }
        case .keyboardReturn: type(.returnKey)
        case .keyboardCaret(let direction): type(.caret(direction))
        case .openToolMenu:
            poster.releaseButtons()
            toolMenu = DesktopMenu(items: DesktopTool.tools(split: panes.count == 2))
            layer = .toolMenu
            SoundEffectService.shared.play(.openPanel)
        case .openEditMenu:
            poster.releaseButtons()
            editMenu = DesktopMenu(items: EditTool.allCases)
            layer = .editMenu
            SoundEffectService.shared.play(.openPanel)
        case .openQuickMenu: openQuickMenu()
        case .menuMove(let direction): moveMenu(direction)
        case .changeVolume(let delta):
            guard let current = SystemVolume.level else { return show(L10n.text("This output has no volume control")) }
            let next = VolumeStep.next(current, by: delta)
            if SystemVolume.set(next) {
                volume = next
                SoundEffectService.shared.play(.focus)
            }
        case .menuChoose: chooseInMenu()
        case .closeMenu:
            // Closed without choosing: the back cue (a choice already played its own).
            SoundEffectService.shared.play(.back)
            closeLayer()
        case .openSearch: openSearch()
        case .closeSearch: closeLayer()
        case .searchMove(let direction):
            search.move(direction)
            ControllerHaptics.shared.pulse()
        case .searchActivate:
            if let result = search.activate(commands: menus.commands) { runSearch(result) }
        case .searchRunFirst:
            if let first = search.results.first { runSearch(first) }
        case .dialogConfirm: answerDialog(confirm: true)
        case .dialogCancel: answerDialog(confirm: false)
        case .letterJump(let forward):
            if picker?.jump(forward: forward) == true { SoundEffectService.shared.play(.focus) }
        }
    }

    /// Back to the app: menus and the keyboard close, and the hints show again for a moment. A game held under
    /// the quick menu gets the front back; the split picker gives the app on screen its whole area again.
    func closeLayer() {
        toolMenu = nil
        editMenu = nil
        quickMenu = nil
        cancelSplitPick()
        layer = .app
        releaseGame(resume: true)
        flashHints()
    }

    // MARK: Pointer and focus

    func togglePointerMode() { setPointerMode(pointerMode.toggled, from: .button) }

    enum PointerModeSource { case button, touchpad }

    /// L3 and the tools switch the mode; a slide on the touchpad switches to Cursor. The app keeps it this session.
    func setPointerMode(_ mode: PointerMode, from source: PointerModeSource) {
        guard mode != pointerMode else { return }
        pointerMode = mode
        if let bundleID = front?.bundleIdentifier { pointerModes[bundleID] = pointerMode }
        // The touchpad puts the pointer where the finger goes: no jump to the focused control first.
        if pointerMode == .cursor, source == .touchpad {
            navigator.clear()
        } else if pointerMode == .cursor {
            if let ring = focusRing {
                let mainHeight = NSScreen.screens.first?.frame.height ?? 0
                let ax = DesktopLayout.axRect(fromAppKit: ring, mainHeight: mainHeight)
                poster.warp(to: CGPoint(x: ax.midX, y: ax.midY))
            }
            navigator.clear()
            revealPointer()
        } else {
            pointerShownUntil = 0
            onPointer?(nil)
        }
        show(pointerMode == .cursor ? L10n.text("Cursor") : L10n.text("Focus"))
        // The buttons mean something else now (L1 and R1 click with the pointer): their hints show again.
        flashHints()
    }

    /// Back: the app's own Back menu item (⌘[), which follows no keyboard layout; else the window's Back button.
    func back() {
        menus.runShortcut(character: "[") { [weak self] pressed in
            guard let self, !pressed else { return }
            self.menus.pressBackButton { [weak self] pressed in
                if !pressed { self?.show(L10n.text("This app has no Back")) }
            }
        }
    }

    /// Closes the app in front: the active pane, or a game or app SwiftDeck did not open. A game held under the
    /// quick menu is closed where it is: SwiftDeck, already in front, shows its home once it quits.
    func closeFrontApp() {
        holdProgress = nil
        let held = heldGame
        releaseGame(resume: false)
        closeLayer()
        guard let front = held ?? front, !front.isTerminated else { return }
        show(L10n.format("Closing %@", [front.localizedName ?? ""]))
        quit(front)
    }

    // MARK: Dialogs

    /// Menu and Back over a dialog: its default or cancel button, pressed through Accessibility; Return or Escape
    /// when the dialog does not name the button (or refuses the press). SwiftDeck's own dialogs are answered by
    /// AppKit directly.
    func answerDialog(confirm: Bool) {
        ControllerHaptics.shared.pulse(.choose)
        if confirm { SoundEffectService.shared.play(.click) } else { SoundEffectService.shared.play(.back) }
        let key: DesktopKey = confirm ? .returnKey : .escape
        let fallback = KeyChord(key)
        if drivesOwnDialog { return answerOwnDialog(confirm: confirm, fallback: fallback) }
        guard let button = confirm ? dialog?.confirm : dialog?.cancel else { return poster.key(fallback) }
        DesktopAX.queue.async { [weak self] in
            guard !button.perform(kAXPressAction) else { return }
            Task { @MainActor [weak self] in self?.poster.key(fallback) }
        }
    }

    private func answerOwnDialog(confirm: Bool, fallback: KeyChord) {
        let window = NSApp.modalWindow ?? NSApp.keyWindow
        let dialog = window?.attachedSheet ?? window
        if let panel = dialog as? NSSavePanel {
            if confirm { panel.ok(nil) } else { panel.cancel(nil) }
        } else if confirm, let button = dialog?.defaultButtonCell {
            button.performClick(nil)
        } else {
            poster.key(fallback)
        }
    }

    /// SwiftDeck's own dialog, while SwiftDeck is in front: the overlay draws only its hints over it.
    func syncOwnDialog() {
        let open = isOwnDialogOpen()
        guard open != (dialog != nil) else { return }
        // The controller drives the dialog as a mouse with SwiftDeck's pointer: macOS's hides while it is open.
        defer { updateSystemCursor() }
        guard open else {
            dialog = nil
            onPointer?(nil)
            return
        }
        let window = NSApp.modalWindow ?? NSApp.keyWindow
        // A real mouse moving over the dialog must reach the local monitor, to bring macOS's pointer back.
        (window?.attachedSheet ?? window)?.acceptsMouseMovedEvents = true
        let panel = (window?.attachedSheet ?? window) as? NSSavePanel
        dialog = AXFocusWatcher.Dialog(confirmTitle: panel.map { $0.prompt.isEmpty ? L10n.text("Choose") : $0.prompt },
                                       cancelTitle: L10n.text("Cancel"))
    }

    // MARK: Keyboard

    func openKeyboard(auto: Bool) {
        keyboard = OnScreenKeyboard()
        keyboardAutoOpened = auto
        // Keep the field in sight: the keyboard sits at the top when the field is in the lower half.
        if let frame = lastFocus?.frame, screenFrame != .zero {
            // AppKit's y grows upwards: the lower half is below the screen's middle.
            keyboardAtTop = Self.appKit(frame).midY < screenFrame.midY
        } else {
            keyboardAtTop = false
        }
        layer = .keyboard
    }

    /// A key typed from the keyboard (or a shortcut button) goes to the search's query or to the app.
    func type(_ output: KeyboardOutput) {
        ControllerHaptics.shared.pulse(.choose)
        if layer == .search {
            if let result = search.type(output, commands: menus.commands) { runSearch(result) }
            return
        }
        switch output {
        case .text(let text): poster.type(text)
        case .delete: poster.key(KeyChord(.delete))
        case .returnKey: poster.key(KeyChord(.returnKey))
        case .caret(let direction): poster.key(KeyChord(Self.arrowKey(direction)))
        case .hide: closeLayer()
        case .none: break
        }
    }

    // MARK: Strips

    /// The quick menu (Home): the open apps (the one in front first, then by when they were last in front), the
    /// home and closing the app in front. It opens over games too.
    func openQuickMenu() {
        poster.releaseButtons()
        let own = ProcessInfo.processInfo.processIdentifier
        let open = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != own
        }
        // Over a split picker the quick menu starts from the app alone.
        cancelSplitPick()
        let front = self.front?.processIdentifier
        switcher = Dictionary(open.map { app in
            (app.processIdentifier, SwitcherApp(name: app.localizedName ?? app.bundleIdentifier ?? "",
                                                icon: app.icon, isGame: isGame(app)))
        }, uniquingKeysWith: { first, _ in first })
        let order = AppSwitcher.order(open: open.map(\.processIdentifier), lastActive: lastActive, front: front)
        quickMenu = AppSwitcher.menu(apps: order, canClose: front != nil && front != own)
        volume = SystemVolume.level
        layer = .quickMenu
        SoundEffectService.shared.play(.openPanel)
        holdGame()
    }

    private func moveMenu(_ direction: MoveDirection) {
        var moved = false
        switch layer {
        case .toolMenu: moved = toolMenu?.move(direction) ?? false
        case .editMenu: moved = editMenu?.move(direction) ?? false
        case .quickMenu: moved = quickMenu?.move(direction) ?? false
        case .picker: moved = picker?.move(direction) ?? false
        default: break
        }
        // The interface's move cue, with its pulse (`SoundEffectService` vibrates the controller with it).
        if moved { SoundEffectService.shared.play(.focus) }
    }

    private func chooseInMenu() {
        SoundEffectService.shared.play(.click)
        switch layer {
        case .toolMenu:
            if let tool = toolMenu?.choose(needsConfirmation: { _ in false }) { chooseTool(tool) }
        case .editMenu:
            if let edit = editMenu?.choose(needsConfirmation: { _ in false }) { chooseEdit(edit) }
        case .quickMenu:
            guard var menu = quickMenu else { return }
            // Closing asks for a second A: a game closed by mistake loses what was not saved.
            let item = menu.choose(needsConfirmation: \.needsConfirmation)
            quickMenu = menu
            if let item { chooseQuick(item) }
        case .picker:
            choosePickedApp()
        default:
            break
        }
    }

    private func chooseTool(_ tool: DesktopTool) {
        closeLayer()
        switch tool {
        case .keyboard: openKeyboard(auto: false)
        case .search: openSearch()
        case .edit: run(.openEditMenu)
        case .switchApp: openQuickMenu()
        case .pointerMode: togglePointerMode()
        case .hints:
            let always = !(settings?.settings.tvAlwaysShowHints ?? false)
            settings?.settings.tvAlwaysShowHints = always
            flashHints()
            show(always ? L10n.text("Button hints: always shown") : L10n.text("Button hints: shown for a moment"))
        case .split: startSplitPick()
        case .swapPane: swapPane()
        case .swapSides: swapSides()
        case .rotateSplit: setOrientation(orientation.toggled)
        case .unsplit: unsplit()
        case .home: goHome()
        case .closeApp: closeFrontApp()
        }
    }

    /// An edit: the app's menu item with that shortcut when it has one, else the keys.
    private func chooseEdit(_ edit: EditTool) {
        closeLayer()
        let chord = edit.chord
        guard case .letter(let letter) = chord.key else { return }
        menus.runShortcut(character: String(letter), modifiers: chord.shift ? 1 : 0) { [weak self] pressed in
            if !pressed { self?.poster.key(chord) }
        }
        show(edit.title)
    }

    private func chooseQuick(_ item: QuickMenuItem) {
        switch item {
        case .app(let pid):
            // The game under the menu chosen again: it simply gets the front back.
            let resume = pid == heldGame?.processIdentifier
            releaseGame(resume: resume)
            closeLayer()
            guard !resume, pid != front?.processIdentifier,
                  let app = NSRunningApplication(processIdentifier: pid) else { return }
            bringForward(app)
        case .home:
            goHome()
        case .close:
            closeFrontApp()
        case .sleep:
            closeLayer()
            MacPower.sleep()
        }
    }

    // MARK: Search

    func openSearch() {
        search = AppSearchState()
        layer = .search
        if let pid = watcher.pid {
            menus.load(pid: pid) { [weak self] commands in self?.search.update(commands: commands) }
        }
    }

    private func runSearch(_ result: AppSearchResult) {
        closeLayer()
        switch result {
        case .command(let command):
            menus.run(command.id)
        case .findInPage(let query):
            menus.runShortcut(character: "F") { [weak self] pressed in
                guard let self else { return }
                if !pressed { self.poster.key(KeyChord(.letter("f"), command: true)) }
                // The find field needs a moment to take the focus before the text arrives.
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    self?.poster.type(query)
                }
            }
        }
    }

    static func arrowKey(_ direction: MoveDirection) -> DesktopKey {
        switch direction {
        case .left: return .left
        case .right: return .right
        case .up: return .up
        case .down: return .down
        }
    }
}
