import ApplicationServices
import AppKit
import NXLibraryCore

/// Watches the app in front through Accessibility: which element takes the keyboard focus (a text field opens
/// the on-screen keyboard), whether a dialog is in front (Menu and Back answer it) and which windows appear (a new
/// window is placed in the app area). One app at a time.
@MainActor
final class AXFocusWatcher {
    struct Focus: Equatable {
        let isTextInput: Bool
        /// AX coordinates.
        let frame: CGRect?
        /// The dialog in front of the app, if one is.
        var dialog: Dialog?
    }

    /// A dialog in front (a file picker, a Save sheet, an alert) and its two answers. A button the dialog does
    /// not name is nil: Return and Escape stand in for it. SwiftDeck's own dialogs carry only titles.
    struct Dialog: Equatable {
        var confirm: AXElement?
        var cancel: AXElement?
        var confirmTitle: String?
        var cancelTitle: String?
    }

    var onFocus: ((Focus) -> Void)?
    var onWindowCreated: ((AXElement) -> Void)?

    private var observer: AXObserver?
    private(set) var pid: pid_t?
    /// Browsers told an assistive app is there; told otherwise when SwiftDeck quits, as VoiceOver does, so they
    /// stop building the page's full tree for nobody.
    private static var enhanced: Set<pid_t> = []

    func watch(_ pid: pid_t, bundleID: String? = nil) {
        guard pid != self.pid else { return }
        stop()
        self.pid = pid
        var created: AXObserver?
        guard AXObserverCreate(pid, axFocusWatcherCallback, &created) == .success, let created else { return }
        let app = AXElement.application(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        // A sheet or a dialog that opens or closes moves the focus; the focused window's change covers one that
        // keeps it (an alert of an app whose field had none).
        for name in [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification,
                     kAXWindowCreatedNotification] {
            AXObserverAddNotification(created, app.ref, name as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
        // Electron apps build their Accessibility tree only when asked to; Chromium browsers also need to be told an
        // assistive app is there before they expose the page (not only their toolbar).
        let chromium = bundleID.map(AXRoles.chromiumBrowsers.contains) ?? false
        if chromium { Self.enhanced.insert(pid) }
        DesktopAX.queue.async {
            app.set("AXManualAccessibility", kCFBooleanTrue)
            if chromium { app.set("AXEnhancedUserInterface", kCFBooleanTrue) }
        }
    }

    /// At quit: every browser SwiftDeck switched on goes back to normal. Waits for the answers (short timeouts).
    static func releaseBrowsers() {
        let pids = enhanced
        enhanced = []
        DesktopAX.queue.sync {
            for pid in pids where NSRunningApplication(processIdentifier: pid) != nil {
                AXElement.application(pid).set("AXEnhancedUserInterface", kCFBooleanFalse)
            }
        }
    }

    func stop() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        pid = nil
    }

    /// Reads the focused element now, as the watcher would report it (an app that comes back to the front).
    func readFocus() {
        guard let pid else { return }
        DesktopAX.queue.async { [weak self] in
            let focused = AXElement.application(pid).element(kAXFocusedUIElementAttribute)
            let focus = focused.map { Self.describe($0, pid: pid) }
            Task { @MainActor in
                guard let self, self.pid == pid, let focus else { return }
                self.onFocus?(focus)
            }
        }
    }

    fileprivate func received(_ notification: String, element: AXElement) {
        let pid = self.pid
        DesktopAX.queue.async { [weak self] in
            if notification == kAXWindowCreatedNotification {
                Task { @MainActor in
                    guard let self, self.pid == pid else { return }
                    self.onWindowCreated?(element)
                }
                return
            }
            // For a window change, the element that has the focus inside it.
            let focused = notification == kAXFocusedUIElementChangedNotification ? element
                : AXElement.application(element.pid ?? pid ?? 0).element(kAXFocusedUIElementAttribute) ?? element
            let focus = Self.describe(focused, pid: pid)
            Task { @MainActor in
                guard let self, self.pid == pid else { return }
                self.onFocus?(focus)
            }
        }
    }

    nonisolated private static func describe(_ element: AXElement, pid: pid_t?) -> Focus {
        Focus(isTextInput: AXRoles.isTextInput(role: element.role, subrole: element.subrole)
                && element.bool("AXEnabled") != false,
              frame: element.frame,
              dialog: pid.flatMap(dialog))
    }

    /// The dialog of the app's focused window: a sheet over it, or the window itself when it is a dialog, or any
    /// window naming both a default and a cancel button (Open and Save panels of apps that are not sandboxed).
    nonisolated static func dialog(of pid: pid_t) -> Dialog? {
        guard let window = AXElement.application(pid).element(kAXFocusedWindowAttribute) else { return nil }
        let sheet = window.children.first { $0.role == kAXSheetRole }
        let host = sheet ?? window
        let confirm = host.element(kAXDefaultButtonAttribute)
        let cancel = host.element(kAXCancelButtonAttribute)
        let isDialog = sheet != nil || window.subrole == kAXDialogSubrole || window.subrole == kAXSystemDialogSubrole
        guard isDialog || (confirm != nil && cancel != nil) else { return nil }
        return Dialog(confirm: confirm, cancel: cancel, confirmTitle: confirm?.title, cancelTitle: cancel?.title)
    }
}

private func axFocusWatcherCallback(_ observer: AXObserver, _ element: AXUIElement, _ notification: CFString,
                                    _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let watcher = Unmanaged<AXFocusWatcher>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    let element = AXElement(ref: element)
    MainActor.assumeIsolated { watcher.received(name, element: element) }
}
