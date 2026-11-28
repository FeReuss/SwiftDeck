import AppKit
import NXLibraryCore

/// Puts an app's window where TV mode wants it: a pane of the app area (with a plain title bar tucked under the
/// shell's top margin), or full screen for a game. Works on `DesktopAX.queue`; a window that never appears or an
/// app that refuses is left where it is.
enum WindowPlacer {
    enum Target: Equatable {
        /// A pane in AppKit coordinates; `tucksTitleBar` when it starts under SwiftDeck's status bar, where a plain
        /// title bar can ride above it (`DesktopLayout.tucksTitleBar`).
        case pane(CGRect, tucksTitleBar: Bool)
        case fullScreen
    }

    /// How long to wait for an app that is still starting to show a window.
    static let windowWait: TimeInterval = 6

    /// Places the app's front window, waiting for it when the app has just been opened. The wait asks again every
    /// tenth of a second without holding `DesktopAX.queue` in between, so focus moves and menus keep answering
    /// while a slow app starts.
    static func place(pid: pid_t, target: Target, mainHeight: CGFloat, completion: @escaping @MainActor (Bool) -> Void) {
        let deadline = Date().addingTimeInterval(windowWait)
        func attempt() {
            let app = AXElement.application(pid)
            if let window = DesktopAX.frontWindow(of: app) {
                let placed = apply(target, to: window, mainHeight: mainHeight)
                Task { @MainActor in completion(placed) }
            } else if Date() < deadline {
                DesktopAX.queue.asyncAfter(deadline: .now() + 0.1, execute: attempt)
            } else {
                Task { @MainActor in completion(false) }
            }
        }
        DesktopAX.queue.async(execute: attempt)
    }

    /// Places a window TV mode did not open itself (a new window of an app on screen). Call on `DesktopAX.queue`.
    static func placeNow(_ window: AXElement, target: Target, mainHeight: CGFloat) {
        guard window.subrole == kAXStandardWindowSubrole else { return }
        _ = apply(target, to: window, mainHeight: mainHeight)
    }

    private static func apply(_ target: Target, to window: AXElement, mainHeight: CGFloat) -> Bool {
        // With AXEnhancedUserInterface on (a Chromium browser), an app animates every frame change and ends
        // somewhere else: off while the window moves, then back on.
        let app = window.pid.map(AXElement.application)
        let enhanced = app?.bool("AXEnhancedUserInterface") == true
        if enhanced { app?.set("AXEnhancedUserInterface", kCFBooleanFalse) }
        defer { if enhanced { app?.set("AXEnhancedUserInterface", kCFBooleanTrue) } }
        switch target {
        case .fullScreen:
            if window.bool("AXFullScreen") == true { return true }
            return window.isSettable("AXFullScreen") && window.set("AXFullScreen", kCFBooleanTrue)
        case .pane(let pane, let tucksTitleBar):
            // A full-screen window lives in its own Space: bring it back first.
            if window.bool("AXFullScreen") == true { window.set("AXFullScreen", kCFBooleanFalse) }
            let axPane = DesktopLayout.axRect(fromAppKit: pane, mainHeight: mainHeight)
            guard window.isSettable(kAXSizeAttribute) else {
                // Fixed-size windows (Calculator, some settings panes) keep their size, centred in the pane.
                guard let size = window.frame?.size, window.isSettable(kAXPositionAttribute) else { return false }
                return window.setFrame(DesktopLayout.centred(size: size, in: axPane))
            }
            let frame = tucksTitleBar ? concealed(axPane, window: window) : nil
            return window.setFrame(frame ?? axPane)
        }
    }

    /// The frame that hides a plain title bar under the shell's margin, or nil when the window has a toolbar (its
    /// controls stay reachable) or no close button to measure the bar by.
    private static func concealed(_ axPane: CGRect, window: AXElement) -> CGRect? {
        guard !window.children.contains(where: { $0.role == kAXToolbarRole }),
              let close = window.element(kAXCloseButtonAttribute)?.frame,
              let frame = window.frame else { return nil }
        return DesktopLayout.concealingTitleBar(pane: axPane,
                                                titleBar: DesktopLayout.titleBarHeight(window: frame, closeButton: close))
    }
}
