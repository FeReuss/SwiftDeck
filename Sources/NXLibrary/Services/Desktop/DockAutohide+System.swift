import AppKit
import NXLibraryCore

extension DockAutohide {
    /// The real Dock: macOS's `com.apple.dock` `autohide` preference, applied by restarting the Dock.
    static let system = DockAutohide(
        isOn: {
            (CFPreferencesCopyAppValue("autohide" as CFString, "com.apple.dock" as CFString) as? NSNumber)?.boolValue ?? false
        },
        apply: { on in
            CFPreferencesSetAppValue("autohide" as CFString, on as CFBoolean, "com.apple.dock" as CFString)
            CFPreferencesAppSynchronize("com.apple.dock" as CFString)
            // The Dock reads the setting when it starts; macOS restarts it at once.
            let restart = Process()
            restart.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            restart.arguments = ["Dock"]
            try? restart.run()
        },
        marker: AppData.preferences)
}
