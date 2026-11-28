import AppKit
import Combine
import NXLibraryCore

/// TV mode's hold on the apps it opens: which app (or two) are on screen and where, what SwiftDeck draws over
/// them, and what each controller command does there. `DesktopInputDriver` feeds it the controller;
/// `DesktopOverlayController` draws what it publishes. Commands are run in `DesktopSession+Commands.swift`.
@MainActor
final class DesktopSession: ObservableObject {
    struct Pane: Equatable, Identifiable {
        let pid: pid_t
        let bundleID: String
        let name: String
        var id: pid_t { pid }
    }

    /// An open app as the quick menu shows it.
    struct SwitcherApp: Equatable {
        let name: String
        let icon: NSImage?
        let isGame: Bool
    }

    // What the overlay draws.
    @Published private(set) var isEnabled = false
    /// An app of the Mac (not SwiftDeck) is in front: the shell's frame and tools are over it.
    @Published private(set) var isAppInFront = false
    /// The app in front is a game: the controller is its own, and SwiftDeck draws nothing but the quick menu.
    @Published private(set) var isGameInFront = false
    @Published private(set) var frontName = ""
    @Published private(set) var frontIcon: NSImage?
    @Published var layer: DesktopLayer = .app
    @Published var pointerMode: PointerMode = .focus
    @Published private(set) var panes: [Pane] = []
    @Published private(set) var orientation: SplitOrientation = .horizontal
    @Published private(set) var activePane = 0
    /// Back on its way to closing the app, 0...1.
    @Published var holdProgress: Double?
    /// The focused control, in AppKit coordinates.
    @Published private(set) var focusRing: CGRect?
    @Published var keyboard = OnScreenKeyboard()
    @Published var keyboardAtTop = false
    @Published var search = AppSearchState()
    @Published var toolMenu: DesktopMenu<DesktopTool>?
    @Published var editMenu: DesktopMenu<EditTool>?
    @Published var quickMenu: DesktopMenu<QuickMenuItem>?
    /// The open apps the quick menu lists, by process identifier.
    @Published var switcher: [Int32: SwitcherApp] = [:]
    /// The Mac's volume while the quick menu shows it; nil for an output without a volume of its own.
    @Published var volume: Float?
    @Published var shiftHeld = false
    /// The button hints show for a moment when an app comes forward or a layer closes, then step aside.
    @Published private(set) var hintsShown = false
    @Published private(set) var toast: String?
    @Published private(set) var accessibilityGranted = AccessibilityAccess.isGranted
    /// The split picker: the apps that can share the screen, drawn over the free half while the app on screen
    /// already sits in the other.
    @Published var picker: DesktopGrid<String>?
    /// A dialog in front (of the app, or SwiftDeck's own): Menu and Back answer it and the hints name its buttons.
    @Published var dialog: AXFocusWatcher.Dialog?
    /// The app area (AppKit global coordinates): where app windows go, on SwiftDeck's screen.
    @Published private(set) var appArea: CGRect = .zero
    /// SwiftDeck's screen (AppKit global coordinates): the television when the Mac drives one beside its display.
    @Published private(set) var screenFrame: CGRect = .zero

    /// The shell brings SwiftDeck forward on its TV home.
    var onGoHome: (() -> Void)?
    /// SwiftDeck takes the front over a game while the quick menu is open (true), and lets go (false).
    var onHoldGame: ((Bool) -> Void)?
    /// Bundle IDs that are games of the library (nxnative builds): the controller is theirs.
    var isLibraryGame: (String) -> Bool = { _ in false }
    /// A game of the library is starting (its launch screen is up): whatever comes forward meanwhile (Steam, the
    /// game) is left alone, as the launch cover expects.
    var isGameLaunching: () -> Bool = { false }
    /// The large pointer moved (Quartz coordinates) or hid (nil).
    var onPointer: ((CGPoint?) -> Void)?
    /// A native dialog of SwiftDeck's own is open (a file picker, an alert): its screens' controller navigation
    /// yields to it, so the controller drives it as a mouse instead.
    var isOwnDialogOpen: () -> Bool = { false }

    let poster = SystemEventPoster()
    /// The large pointer's style and the button held, for the pointer window.
    let cursorLook = CursorLook()
    let watcher = AXFocusWatcher()
    let navigator = AXFocusNavigator()
    let menus = MenuCommandReader()
    private(set) weak var settings: AppSettingsStore?
    private(set) weak var catalog: MacAppCatalogModel?
    /// The app in front as the session sees it (never SwiftDeck): still the game while SwiftDeck holds it.
    private(set) var front: NSRunningApplication?
    /// The game under the quick menu. Games read the controller only while they are the active app, so SwiftDeck
    /// takes the front while the menu is open (its windows stay on the game's Space) and gives it back after.
    private(set) var heldGame: NSRunningApplication?
    var keyboardAutoOpened = false
    var lastFocus: AXFocusWatcher.Focus?
    var pointerShownUntil: TimeInterval = 0
    /// Where the touchpad finger was when the pointer last moved: slow slides add up, jitter stays still.
    var touchAnchor: CGPoint?
    /// When each app was last in front, for the quick menu's order.
    var lastActive: [Int32: TimeInterval] = [:]
    /// The pointer mode chosen in each app this session (L3, or the automatic switch): coming back to the app
    /// keeps it. Apps never chosen start in the setting's mode.
    var pointerModes: [String: PointerMode] = [:]
    /// The app being opened: its activation arrives before the open finishes and must not be taken for an app
    /// that came forward by itself.
    private var opening: String?
    /// A real mouse (or trackpad) moved after the controller last did: macOS's pointer shows for it and SwiftDeck's
    /// hides, until the controller is used again. Never both at once.
    private var mouseInUse = false
    private var observers: [NSObjectProtocol] = []
    private var mouseMonitors: [Any] = []
    private var toastTask: Task<Void, Never>?
    private var hintsTask: Task<Void, Never>?
    private var settingsWatch: AnyCancellable?
    private var styleWatch: AnyCancellable?
    private var hintsWatch: AnyCancellable?
    private var controllerWatch: AnyCancellable?

    init() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil,
                                            queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.frontChanged(app) }
        })
        observers.append(center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil,
                                            queue: .main) { _ in
            // A Space change may show macOS's pointer again.
            MainActor.assumeIsolated { SystemCursor.reassert() }
        })
        observers.append(center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil,
                                            queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.terminated(app) }
        })
        watcher.onFocus = { [weak self] focus in self?.focusChanged(focus) }
        watcher.onWindowCreated = { [weak self] window in self?.windowCreated(window) }
        navigator.onChange = { [weak self] frame in
            self?.focusRing = frame.map(Self.appKit)
            if frame != nil { ControllerHaptics.shared.pulse() }
        }
        navigator.onEdge = { [weak self] direction, frame in self?.scrollPastEdge(direction, from: frame) }
        navigator.onNothingToFocus = { [weak self] in
            guard let self, self.pointerMode == .focus, self.layer == .app else { return }
            self.togglePointerMode()
            self.show(L10n.text("Nothing to focus in this app: cursor"))
        }
    }

    func configure(settings: AppSettingsStore, catalog: MacAppCatalogModel) {
        self.settings = settings
        self.catalog = catalog
        isEnabled = settings.settings.tvMode
        pointerMode = settings.settings.tvPointerMode
        settingsWatch = settings.$settings.map(\.tvPointerMode).removeDuplicates().sink { [weak self] mode in
            self?.pointerMode = mode
        }
        styleWatch = settings.$settings.map(\.tvCursorStyle).removeDuplicates().sink { [weak self] style in
            self?.cursorLook.style = style
        }
        hintsWatch = settings.$settings.map(\.tvAlwaysShowHints).removeDuplicates().dropFirst().sink { [weak self] _ in
            self?.flashHints()
        }
        refreshAccess()
        appArea = Self.currentAppArea()
        screenFrame = Self.tvScreen()?.frame ?? .zero
        // Over an app the controller is the only way in: say when it goes, and when it is back.
        controllerWatch = GameControllerService.shared.$isGamepadConnected.removeDuplicates().dropFirst()
            .sink { [weak self] connected in
                guard let self, self.isAppInFront else { return }
                self.show(connected ? L10n.format("%@ connected", [GameControllerService.shared.activeControllerName])
                                    : L10n.text("Controller disconnected"))
            }
        // A real mouse brings macOS's pointer back; the controller's own events carry `SystemEventPoster.marker`.
        // Over other apps the global monitor sees it, over SwiftDeck's own dialogs the local one.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .scrollWheel]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            let ours = Self.isOurs(event)
            MainActor.assumeIsolated { if !ours { self?.realMouseMoved() } }
        }) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            if !Self.isOurs(event) { self?.realMouseMoved() }
            return event
        }) {
            mouseMonitors.append(local)
        }
    }

    private nonisolated static func isOurs(_ event: NSEvent) -> Bool {
        event.cgEvent?.getIntegerValueField(.eventSourceUserData) == SystemEventPoster.marker
    }

    private func realMouseMoved() {
        guard !mouseInUse else { return }
        mouseInUse = true
        updateSystemCursor()
    }

    func refreshAccess() { accessibilityGranted = AccessibilityAccess.isGranted }

    // MARK: Apps

    /// Opens an app (or brings it forward) in the app area; a game opens full screen.
    func open(_ app: MacApp) { open(app, splitting: false) }

    /// `splitting`: the split picker chose it; it joins the app on screen in the other half.
    private func open(_ app: MacApp, splitting requested: Bool) {
        guard isEnabled else {
            NSWorkspace.shared.openApplication(at: app.url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        refreshAccess()
        if !accessibilityGranted {
            AccessibilityAccess.request()
            show(L10n.text("Allow Accessibility for SwiftDeck to control apps"))
        }
        // Still quitting since SwiftDeck closed it: opening now would reach the instance on its way out (and come
        // to nothing when it ends). It gets a few seconds to end first.
        let quitting = catalog?.isClosing(app.bundleID) == true
            ? NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).first { !$0.isTerminated }
            : nil
        catalog?.noteOpened(app.bundleID)
        let primary = panes.first
        let splitting = requested && panes.count == 1 && primary?.bundleID != app.bundleID
        opening = app.bundleID
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        guard let quitting else { return launch(app, configuration: configuration, primary: primary, splitting: splitting) }
        Task { @MainActor [weak self] in
            var waited = 0
            while !quitting.isTerminated, waited < 50 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                waited += 1
            }
            self?.launch(app, configuration: configuration, primary: primary, splitting: splitting)
        }
    }

    /// Opens the app (or reopens it, running: it gets a window if it has none) and places it.
    private func launch(_ app: MacApp, configuration: NSWorkspace.OpenConfiguration, primary: Pane?, splitting: Bool) {
        NSWorkspace.shared.openApplication(at: app.url, configuration: configuration) { [weak self] running, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.opening == app.bundleID { self.opening = nil }
                guard let running else {
                    self.show(L10n.format("%@ could not open", [app.name]))
                    return
                }
                let pane = Pane(pid: running.processIdentifier, bundleID: app.bundleID, name: app.name)
                if splitting, let primary {
                    self.panes = [primary, pane]
                    self.activePane = 1
                } else {
                    self.panes = [pane]
                    self.activePane = 0
                }
                self.arrange(fullScreen: app.isGame && !splitting)
            }
        }
    }

    /// A running app's tile on the home: bring it back, in its pane when it is part of the split. It is reopened as
    /// the Dock does, so an app whose windows were closed shows a new one.
    func activate(bundleID: String) {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first(where: { !$0.isTerminated }) else { return }
        if let index = panes.firstIndex(where: { $0.bundleID == bundleID }) {
            activePane = index
        } else {
            panes = [Pane(pid: running.processIdentifier, bundleID: bundleID, name: running.localizedName ?? bundleID)]
            activePane = 0
        }
        if let url = running.bundleURL {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in }
        } else {
            running.activate()
        }
        arrange(fullScreen: catalog?.byID[bundleID]?.isGame == true && panes.count == 1)
    }

    /// Quits an app (Back held, the quick menu, the home's close). Finder is only hidden: macOS reopens it at once.
    func quit(bundleID: String) {
        for running in NSRunningApplication.runningApplications(withBundleIdentifier: bundleID) {
            quit(running)
        }
    }

    func quit(_ running: NSRunningApplication) {
        if running.bundleIdentifier == "com.apple.finder" {
            running.hide()
            panes.removeAll { $0.pid == running.processIdentifier }
            if panes.isEmpty { goHome() }
            return
        }
        // The home shows it closed at once, however long the app takes to end.
        if let id = running.bundleIdentifier { catalog?.noteClosing(id) }
        running.terminate()
        // A game that ignores the request is force-quit after 5 s, as the library's Close Game does. Never an app:
        // it may be asking whether to save a document.
        guard isGame(running) else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !running.isTerminated { running.forceTerminate() }
        }
    }

    /// The split picker's cell, in points: its columns follow the free half's width.
    static let pickerCell: CGFloat = 168

    /// Split screen: the app on screen moves to its half at once and the other half shows the Mac's apps, driven
    /// by the controller over the app (no trip to SwiftDeck's own window, which would take the controller away).
    func startSplitPick() {
        guard panes.count == 1, let first = panes.first, let catalog else { return }
        let apps = catalog.apps.filter { $0.bundleID != first.bundleID }
        guard !apps.isEmpty else { return show(L10n.text("No other app to open beside it")) }
        let half = DesktopLayout.panes(in: appArea, count: 2, orientation: orientation)[1]
        picker = DesktopGrid(items: apps.map(\.bundleID), names: apps.map(\.name),
                             columns: Int((half.width - 80) / Self.pickerCell))
        layer = .picker
        SoundEffectService.shared.play(.openPanel)
        arrange()
    }

    /// The picker chose: the app opens in the free half.
    func choosePickedApp() {
        guard let id = picker?.selected, let app = catalog?.byID[id] else { return }
        picker = nil
        layer = .app
        open(app, splitting: true)
    }

    /// The picker closed without a choice: the app on screen takes the whole area again.
    func cancelSplitPick() {
        guard picker != nil else { return }
        picker = nil
        if layer == .picker { layer = .app }
        arrange()
    }

    /// Where the panes go (AppKit): the whole app area, or its halves for a split and while the picker is open
    /// (the second half is the picker's).
    var paneRects: [CGRect] {
        DesktopLayout.panes(in: appArea, count: picker != nil ? 2 : max(panes.count, 1), orientation: orientation)
    }

    /// Puts every pane where the layout wants it: the whole area, its halves, or full screen for a game alone.
    func arrange(fullScreen: Bool = false) {
        appArea = Self.currentAppArea()
        screenFrame = Self.tvScreen()?.frame ?? .zero
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let rects = paneRects
        for (index, (pane, rect)) in zip(panes, rects).enumerated() {
            let target = WindowPlacer.Target.pane(rect, tucksTitleBar: DesktopLayout.tucksTitleBar(pane: rect, area: appArea))
            WindowPlacer.place(pid: pane.pid, target: fullScreen ? .fullScreen : target,
                               mainHeight: mainHeight) { [weak self] placed in
                guard let self else { return }
                if !placed && !self.accessibilityGranted {
                    self.show(L10n.text("Allow Accessibility for SwiftDeck to control apps"))
                }
                self.navigator.invalidate()
                if !fullScreen, index == self.activePane { self.parkPointer(in: rect) }
            }
        }
    }

    /// Puts the pointer inside a pane: scrolling goes to the window under it, so the stick scrolls the app in
    /// focus even while no pointer shows (focus mode). A game keeps its own pointer.
    func parkPointer(in pane: CGRect) {
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let ax = DesktopLayout.axRect(fromAppKit: pane, mainHeight: mainHeight)
        poster.warp(to: CGPoint(x: ax.midX, y: ax.minY + ax.height * 0.6))
        if pointerMode == .cursor { revealPointer() }
    }

    func setOrientation(_ next: SplitOrientation) {
        orientation = next
        arrange()
    }

    /// Ends a split: the app in focus keeps the whole area, the other is hidden (it keeps running).
    func unsplit() {
        guard panes.count == 2 else { return }
        let kept = panes[activePane]
        let other = panes[1 - activePane]
        NSRunningApplication(processIdentifier: other.pid)?.hide()
        panes = [kept]
        activePane = 0
        arrange()
    }

    /// The two apps of a split change places; the focus stays with its app.
    func swapSides() {
        guard panes.count == 2 else { return }
        panes.reverse()
        activePane = 1 - activePane
        arrange()
    }

    func swapPane() {
        guard panes.count == 2 else { return }
        activePane = 1 - activePane
        NSRunningApplication(processIdentifier: panes[activePane].pid)?.activate()
        parkPointer(in: paneRects[activePane])
    }

    func goHome() {
        releaseGame(resume: false)
        closeLayers()
        onGoHome?()
        // Already the active app (it held a game): macOS says nothing more, so SwiftDeck's front is taken here.
        if NSApp.isActive { ownInFront() }
    }

    // MARK: A game under the quick menu

    /// The quick menu opened over a game: SwiftDeck takes the front so the game stops reading the controller.
    func holdGame() {
        guard heldGame == nil, isGameInFront, let game = front, !game.isTerminated else { return }
        heldGame = game
        onHoldGame?(true)
    }

    /// The quick menu closed: the game gets the front back (`resume`), or another choice takes it.
    func releaseGame(resume: Bool) {
        guard let game = heldGame else { return }
        heldGame = nil
        onHoldGame?(false)
        if resume, !game.isTerminated { bringForward(game) }
    }

    /// Another app in front, asked by SwiftDeck while it is the active app: it hands the front over first, as
    /// macOS's cooperative activation expects.
    func bringForward(_ app: NSRunningApplication) {
        if NSApp.isActive { NSApp.yieldActivation(to: app) }
        app.activate()
    }

    // MARK: Front app

    private func frontChanged(_ app: NSRunningApplication?) {
        guard isEnabled, let app, app.activationPolicy == .regular else { return }
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            // SwiftDeck took the front to hold a game under the quick menu: the game is still what is on screen.
            if heldGame != nil { return }
            lastActive[app.processIdentifier] = ProcessInfo.processInfo.systemUptime
            return ownInFront()
        }
        lastActive[app.processIdentifier] = ProcessInfo.processInfo.systemUptime
        // Something else came forward while a game was held (a notification, the keyboard): the hold is over.
        if heldGame != nil {
            heldGame = nil
            onHoldGame?(false)
        }
        front = app
        dialog = nil
        isAppInFront = true
        isGameInFront = isGame(app) || isGameLaunching()
        frontName = app.localizedName ?? ""
        frontIcon = app.icon
        closeLayers()
        if let index = panes.firstIndex(where: { $0.pid == app.processIdentifier }) {
            activePane = index
        } else if app.bundleIdentifier != nil, app.bundleIdentifier == opening {
            // Opened from SwiftDeck: `open` places it once the launch finishes.
        } else if isGameInFront {
            // A game started from the library or by Steam keeps its own window and screen mode.
        } else {
            // An app that came forward by itself (a link that opened Mail, the quick menu): it takes the screen.
            panes = [Pane(pid: app.processIdentifier, bundleID: app.bundleIdentifier ?? "", name: frontName)]
            activePane = 0
            arrange()
        }
        navigator.attach(isGameInFront ? nil : app.processIdentifier)
        pointerMode = app.bundleIdentifier.flatMap { pointerModes[$0] } ?? settings?.settings.tvPointerMode ?? .focus
        if isGameInFront {
            watcher.stop()
            onPointer?(nil)
        } else {
            watcher.watch(app.processIdentifier, bundleID: app.bundleIdentifier)
            watcher.readFocus()
            menus.attach(pid: app.processIdentifier)
            if pointerMode == .cursor { revealPointer() }
            flashHints()
        }
        updateSystemCursor()
        // Another app came forward: macOS may have shown its pointer for it.
        SystemCursor.reassert()
    }

    /// SwiftDeck itself is in front: nothing is drawn over it and its screens take the controller.
    private func ownInFront() {
        isAppInFront = false
        isGameInFront = false
        front = nil
        dialog = nil
        closeLayers()
        watcher.stop()
        navigator.attach(nil)
        onPointer?(nil)
        updateSystemCursor()
    }

    private func terminated(_ app: NSRunningApplication?) {
        guard let app else { return }
        lastActive[app.processIdentifier] = nil
        if app.processIdentifier == heldGame?.processIdentifier {
            // The held game quit (closed from the quick menu, or it crashed): SwiftDeck is already in front.
            heldGame = nil
            onHoldGame?(false)
            if app.processIdentifier == front?.processIdentifier {
                panes.removeAll { $0.pid == app.processIdentifier }
                return goHome()
            }
        }
        guard let index = panes.firstIndex(where: { $0.pid == app.processIdentifier }) else { return }
        panes.remove(at: index)
        activePane = min(activePane, max(panes.count - 1, 0))
        if panes.isEmpty {
            goHome()
        } else {
            arrange()
            if let pane = panes.first { NSRunningApplication(processIdentifier: pane.pid)?.activate() }
        }
    }

    /// A game: the catalog says so (its category), the library built it, or Steam installed it.
    func isGame(_ app: NSRunningApplication) -> Bool {
        if let id = app.bundleIdentifier {
            if isLibraryGame(id) || catalog?.byID[id]?.isGame == true { return true }
        }
        guard let url = app.bundleURL else { return false }
        if url.path.contains("/steamapps/common/") { return true }
        let category = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        return MacApp.isGame(bundleID: app.bundleIdentifier, category: category)
    }

    private func focusChanged(_ focus: AXFocusWatcher.Focus) {
        lastFocus = focus
        navigator.invalidate()
        if focus.dialog != dialog {
            dialog = focus.dialog
            // A dialog's hints stay while it is open; when it closes they step aside as usual.
            if dialog == nil { flashHints() }
        }
        guard settings?.settings.tvAutoKeyboard ?? true else { return }
        if focus.isTextInput, layer == .app {
            openKeyboard(auto: true)
        } else if !focus.isTextInput, layer == .keyboard, keyboardAutoOpened {
            layer = .app
        }
    }

    private func windowCreated(_ window: AXElement) {
        navigator.invalidate()
        guard let pid = watcher.pid, let index = panes.firstIndex(where: { $0.pid == pid }), !isGameInFront else { return }
        let rects = paneRects
        guard rects.indices.contains(index) else { return }
        let rect = rects[index]
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        let target = WindowPlacer.Target.pane(rect, tucksTitleBar: DesktopLayout.tucksTitleBar(pane: rect, area: appArea))
        DesktopAX.queue.async { WindowPlacer.placeNow(window, target: target, mainHeight: mainHeight) }
    }

    /// The focus reached the last control in view: the page scrolls half a pane and the focus carries on from
    /// where its control went, so the left stick walks a long page from top to bottom.
    private func scrollPastEdge(_ direction: MoveDirection, from frame: CGRect) {
        guard direction == .up || direction == .down, let pane = paneRects.dropFirst(activePane).first else { return }
        let distance = (pane.height * 0.5).rounded()
        poster.scroll(by: CGVector(dx: 0, dy: direction == .down ? -distance : distance))
        // AX frames are y-down: the control moved up by the scroll when going down.
        let moved = frame.offsetBy(dx: 0, dy: direction == .down ? -distance : distance)
        Task { @MainActor [weak self] in
            // The page needs a moment to settle before its controls are read again.
            try? await Task.sleep(nanoseconds: 250_000_000)
            self?.navigator.continueAfterScroll(from: moved, direction: direction)
        }
    }

    // MARK: Pointer

    /// macOS's pointer hides while the controller drives an app or SwiftDeck's own dialog (SwiftDeck draws its
    /// own, always over everything) and comes back for a real mouse, for SwiftDeck's own screens and for games,
    /// which draw theirs. The two pointers never show at once: whichever device moved last owns the pointer.
    func updateSystemCursor() {
        if isEnabled, !mouseInUse, (isAppInFront && !isGameInFront) || drivesOwnDialog {
            SystemCursor.hide()
        } else {
            SystemCursor.show()
            if mouseInUse { onPointer?(nil) }
        }
    }

    /// The controller was used (a button, a stick past its dead zone, the touchpad): it takes the pointer back from
    /// a real mouse at once.
    func controllerUsed() {
        mouseInUse = false
        updateSystemCursor()
    }

    /// Shows the large pointer where the pointer is; in focus mode it hides again after a moment. Not while a real
    /// mouse owns the pointer: macOS's shows then.
    func revealPointer() {
        pointerShownUntil = ProcessInfo.processInfo.systemUptime + 2.5
        guard !mouseInUse else { return }
        onPointer?(poster.location)
    }

    // MARK: Helpers

    func closeLayers() {
        if layer != .app && layer != .passthrough { layer = .app }
        toolMenu = nil
        editMenu = nil
        quickMenu = nil
        picker = nil
        holdProgress = nil
        poster.releaseButtons()
        cursorLook.pressed = nil
        poster.shiftHeld = false
        shiftHeld = false
    }

    /// The hints show now and fade after a few seconds, so they never sit over the app for long; with Always show
    /// button hints on, they stay.
    func flashHints() {
        hintsShown = true
        hintsTask?.cancel()
        guard settings?.settings.tvAlwaysShowHints != true else { return }
        hintsTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self, self.layer == .app else { return }
            self.hintsShown = false
        }
    }

    func show(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    /// SwiftDeck's screen: the one its own window is on (a television beside the Mac's display, or the display
    /// itself), else the main one. Apps open there and the frame is drawn there.
    static func tvScreen() -> NSScreen? {
        NSApp.windows.first { $0.isVisible && $0.canBecomeMain }?.screen ?? NSScreen.screens.first
    }

    /// The app area: the whole of SwiftDeck's screen but the menu bar's strip (SwiftDeck's status bar covers it)
    /// and the Dock when it does not hide.
    static func currentAppArea() -> CGRect {
        guard let screen = tvScreen() else { return .zero }
        return DesktopLayout.appArea(screen: screen.frame, visible: screen.visibleFrame)
    }

    /// AX (Quartz) rectangle → AppKit. Both are global; Quartz's origin is the top left of the menu-bar screen
    /// (`NSScreen.screens.first`), whichever screen SwiftDeck is on.
    static func appKit(_ rect: CGRect) -> CGRect {
        DesktopLayout.appKitRect(fromAX: rect, mainHeight: NSScreen.screens.first?.frame.height ?? 0)
    }
}
