import AppKit
import GameController
import NXLibraryCore
import OSLog

final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let log = Logger(subsystem: "local.nxlibrary", category: "rename")
    /// Set by the shell: true while a build, an update or a save operation still needs this bundle's path.
    @MainActor static var isBusy: () -> Bool = { false }
    /// Set when a helper will reopen this bundle at its current path after the app quits.
    @MainActor static var relaunchScheduled = false
    /// The profile's store outlives the last window so it can finish a selection write when quitting.
    @MainActor static var settingsStore: AppSettingsStore?

    func applicationWillFinishLaunching(_ notification: Notification) {
        SeleneFonts.register()
        // TV mode reads the controller while other apps are in front; the framework wants this before any
        // controller connects. Harmless without TV mode: the library's screens drop input while SwiftDeck is not
        // in front (`GameControllerService`).
        GCController.shouldMonitorBackgroundEvents = true
    }

    /// A release copy still called "NX Library.app" takes its current name on its way out
    /// (`AppBundleRename`); a failure is logged and never holds up quitting.
    func applicationWillTerminate(_ notification: Notification) {
        Self.settingsStore?.flushPendingSelection()
        // TV mode hid the Dock and macOS's pointer for its session: both come back.
        DockAutohide.system.restore()
        MainActor.assumeIsolated {
            SystemCursor.show()
            AXFocusWatcher.releaseBrowsers()
        }
        let bundle = Bundle.main.bundleURL
        guard let target = AppBundleRename.target(
            bundleURL: bundle,
            isRelease: AppUpdate.installability(bundle) != .developer,
            isTranslocated: AppUpdate.isTranslocated(bundle),
            isBusy: Self.relaunchScheduled || Self.isBusy()
        ) else { return }
        do {
            try AppBundleRename.perform(bundleURL: bundle, to: target)
        } catch {
            Self.log.error("Renaming the app to \(target.lastPathComponent, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldHandleReopen(_ sender: NSApplication,
                                       hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        if let window = sender.windows.first(where: { $0.canBecomeKey }) {
            window.makeKeyAndOrderFront(nil)
            return true
        }
        return false
    }
}
