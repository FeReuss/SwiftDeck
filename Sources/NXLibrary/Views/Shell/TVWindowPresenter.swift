import AppKit
import SwiftUI

/// TV mode's window: the whole screen of its own Space, without the Dock, the menu bar or the window buttons.
/// Not macOS full screen: that moves the window to a Space of its own, and every app TV mode opens would then
/// show on the desktop instead of over Arcane. Read once at launch, as Start in fullscreen.
struct TVWindowPresenter: NSViewRepresentable {
    let enabled: Bool
    /// The screen to fill by name (Settings → TV mode → Screen); nil, or a screen no longer connected, is the main one.
    var screenName: String?

    func makeNSView(context: Context) -> TVWindowView { TVWindowView(enabled: enabled) }
    func updateNSView(_ view: TVWindowView, context: Context) {
        guard view.screenName != screenName else { return }
        view.screenName = screenName
        view.presentNow()
    }
    static func dismantleNSView(_ view: TVWindowView, coordinator: ()) { view.stop() }
}

final class TVWindowView: NSView {
    private let enabled: Bool
    var screenName: String?
    private var observers: [NSObjectProtocol] = []

    init(enabled: Bool) {
        self.enabled = enabled
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard enabled, let window else { return }
        let center = NotificationCenter.default
        // The options apply while Arcane is the active app; macOS puts the Dock and the menu bar back for others
        // (the frame of `DesktopOverlayController` covers them there).
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.present() }
        })
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil,
                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.present() }
        })
        DispatchQueue.main.async { [weak self, weak window] in
            guard let window else { return }
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovable = false
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            self?.present()
        }
    }

    func presentNow() { MainActor.assumeIsolated { present() } }

    /// The chosen screen when it is connected, else the main one (the one with the menu bar).
    static func screen(named name: String?) -> NSScreen? {
        name.flatMap { name in NSScreen.screens.first { $0.localizedName == name } } ?? NSScreen.screens.first
    }

    @MainActor
    private func present() {
        guard enabled, let window, let screen = Self.screen(named: screenName) else { return }
        if NSApp.isActive { NSApp.presentationOptions = [.hideDock, .hideMenuBar] }
        if window.styleMask.contains(.fullScreen) { return }
        if window.frame != screen.frame { window.setFrame(screen.frame, display: true) }
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }
}
