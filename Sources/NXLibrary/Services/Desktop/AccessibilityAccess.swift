import ApplicationServices
import AppKit

/// The Accessibility permission TV mode needs to place other apps' windows and to click, scroll and type in them.
/// macOS keeps it per signed app: a development build signed ad hoc is a new app to macOS after every build
/// (`scripts/build_app.sh` takes `ARCANE_SIGN_IDENTITY` for a stable one).
enum AccessibilityAccess {
    static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows macOS's own prompt, which links to the Accessibility list. It never changes the setting itself.
    static func request() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        _ = CGRequestPostEventAccess()
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }
}
