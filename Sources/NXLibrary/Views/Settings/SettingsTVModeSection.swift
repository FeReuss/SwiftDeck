import SwiftUI
import NXLibraryCore

/// Settings → TV mode: the mode itself, the Accessibility access it needs, and how the controller drives apps.
struct SettingsTVModeSection: View {
    @ObservedObject var settings: AppSettingsStore
    let onOpenGameLocations: () -> Void
    /// The Theme screen's Cursor step.
    let onOpenCursor: () -> Void
    let onActions: ([SettingsRowAction]) -> Void
    @Environment(\.seleneCanvas) private var canvas
    @State private var granted = AccessibilityAccess.isGranted

    private var accessValue: String {
        granted ? L10n.text("Allowed") : L10n.text("Not allowed")
    }

    var body: some View {
        VStack(spacing: canvas.u(8)) {
            SeleneToggleRow("TV mode",
                            subtitle: "Full screen without the Dock or the menu bar, the TV home, and your apps driven by the controller. Applies at the next launch.",
                            isOn: $settings.settings.tvMode)
            SeleneValueRow("Accessibility access",
                           subtitle: "Needed to place app windows and to click, scroll and type in them with the controller.",
                           value: accessValue,
                           actionTitle: granted ? nil : "Allow…",
                           action: granted ? nil : allowAccess)
            SeleneCycleRow("Left stick in apps",
                           subtitle: "Focus jumps between buttons, links and fields; Cursor moves a pointer. L3 switches at any time.",
                           value: settings.settings.tvPointerMode.title) { step in
                settings.settings.tvPointerMode = settings.settings.tvPointerMode.stepped(step)
            }
            SeleneCycleRow("Pointer speed", subtitle: "How fast the stick moves the pointer.",
                           value: settings.settings.tvPointerSpeed.title) { step in
                settings.settings.tvPointerSpeed = settings.settings.tvPointerSpeed.stepped(step)
            }
            SeleneCycleRow("Touchpad sensitivity", subtitle: "How far a slide on the DualSense touchpad moves the pointer.",
                           value: settings.settings.tvTouchpadSensitivity.title) { step in
                settings.settings.tvTouchpadSensitivity = settings.settings.tvTouchpadSensitivity.stepped(step)
            }
            SeleneButtonRow("Cursor",
                            subtitle: "The pointer of Cursor mode: its size, its colors at rest and while clicking, its outline and its glow.",
                            buttonTitle: "Customize", action: onOpenCursor)
            SeleneToggleRow("Keyboard on text fields",
                            subtitle: "Opens the on-screen keyboard when a text field takes the focus, over your apps and in SwiftDeck.",
                            isOn: $settings.settings.tvAutoKeyboard)
            SeleneToggleRow("Always show button hints",
                            subtitle: "Keeps the button hints over apps instead of hiding them after a few seconds. Menu → Button hints switches it from any app.",
                            isOn: $settings.settings.tvAlwaysShowHints)
            SeleneCycleRow("Screen",
                           subtitle: "The screen SwiftDeck fills and opens apps on: the main one, or a television connected to the Mac.",
                           value: settings.settings.tvScreenName ?? L10n.text("Main screen")) { step in
                stepScreen(step)
            }
            SeleneToggleRow("Hide the Dock",
                            subtitle: "Hides the Dock automatically while SwiftDeck runs, and puts it back when it quits.",
                            isOn: $settings.settings.tvHideDock)
            SeleneButtonRow("Game locations",
                            subtitle: "Folders and apps where SwiftDeck looks for games: nxnative builds join the library, any other app found there shows in Games.",
                            buttonTitle: "Open", action: onOpenGameLocations)
        }
        .onChange(of: settings.settings.tvHideDock) { _, hide in
            // Applies at once while TV mode runs; the Dock comes back as it was when SwiftDeck quits either way.
            guard GameControllerService.shared.tvMode else { return }
            hide ? DockAutohide.system.engage() : DockAutohide.system.restore()
        }
        .onAppear {
            granted = AccessibilityAccess.isGranted
            publishActions()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Coming back from System Settings with the switch turned on.
            granted = AccessibilityAccess.isGranted
        }
    }

    /// Main screen, then every other connected screen by name, round and round.
    private func stepScreen(_ step: Int) {
        let names: [String?] = [nil] + NSScreen.screens.dropFirst().map { Optional($0.localizedName) }
        let current = names.firstIndex(of: settings.settings.tvScreenName) ?? 0
        settings.settings.tvScreenName = names[((current + step) % names.count + names.count) % names.count]
    }

    private func allowAccess() {
        AccessibilityAccess.request()
        AccessibilityAccess.openSettings()
    }

    private func publishActions() {
        onActions([
            .init(id: "tvMode", title: "TV mode") { settings.settings.tvMode.toggle() },
            .init(id: "tvAccess", title: "Accessibility access") { allowAccess() },
            .value("tvPointerMode", "Left stick in apps") { step in
                settings.settings.tvPointerMode = settings.settings.tvPointerMode.stepped(step)
            },
            .value("tvPointerSpeed", "Pointer speed") { step in
                settings.settings.tvPointerSpeed = settings.settings.tvPointerSpeed.stepped(step)
            },
            .value("tvTouchpad", "Touchpad sensitivity") { step in
                settings.settings.tvTouchpadSensitivity = settings.settings.tvTouchpadSensitivity.stepped(step)
            },
            .init(id: "tvCursorStyle", title: "Cursor") { onOpenCursor() },
            .init(id: "tvAutoKeyboard", title: "Keyboard on text fields") { settings.settings.tvAutoKeyboard.toggle() },
            .init(id: "tvAlwaysShowHints", title: "Always show button hints") {
                settings.settings.tvAlwaysShowHints.toggle()
            },
            .value("tvScreen", "Screen") { step in stepScreen(step) },
            .init(id: "tvHideDock", title: "Hide the Dock") { settings.settings.tvHideDock.toggle() },
            .init(id: "tvGameLocations", title: "Game locations") { onOpenGameLocations() },
        ])
    }
}
