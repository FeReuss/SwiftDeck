import AppKit
import NXLibraryCore

/// The keyboard equivalents of the controller on TV mode's own screens (the home and All apps), as Collection's
/// monitor: arrows move, Return or Space chooses, X and Y are the face buttons. Esc goes back on All apps; on the
/// home it falls through to the shell, which opens the Menu as on Spotlight. Native dialogs, menus and fields keep
/// their keys.
@MainActor
final class TVKeyMonitor {
    private var monitor: Any?

    func install(route: AppRoute, router: AppRouter, viewModel: AppViewModel,
                 handle: @escaping @MainActor (GamepadAction) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak router, weak viewModel] event in
            guard let router, let viewModel, router.route == route, !router.isMenuPresented,
                  !NativeMenuCommands.shared.isTracking, viewModel.alertMessage == nil,
                  viewModel.settingsNotice == nil, !viewModel.isGameOptionsOpen, viewModel.gameToClose == nil,
                  viewModel.gameToRemove == nil, !viewModel.isUpdateOfferOpen, !viewModel.isWelcomeOpen,
                  !viewModel.showSetupCheck, !router.isScreenshotViewerOpen, let window = event.window,
                  !window.isSheet, window.attachedSheet == nil, NSApp.modalWindow == nil,
                  !(window.firstResponder is NSText),
                  event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }
            let action: GamepadAction
            switch event.keyCode {
            case 123: action = .navigateLeft
            case 124: action = .navigateRight
            case 125: action = .navigateDown
            case 126: action = .navigateUp
            case 36, 76, 49: action = .confirm
            case 53 where route != .home: action = .cancel
            case 7: action = .secondaryAction   // X
            case 16: action = .contextAction    // Y
            default: return event               // Tab is View already, for every screen (the shell's monitor).
            }
            MainActor.assumeIsolated { handle(action) }
            return nil
        }
    }

    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

extension GameControllerService {
    /// The top face button, TV mode's Back on every brand: Y (Xbox), triangle (PlayStation), X (Nintendo).
    /// `GamepadAction` names the face buttons by label, so on a Nintendo pad that is `secondaryAction`.
    func isBack(_ action: GamepadAction) -> Bool {
        action == (activeBrand == .nintendoSwitch ? .secondaryAction : .contextAction)
    }

    /// The left face button, TV mode's Context: X (Xbox), square (PlayStation), Y (Nintendo).
    func isContext(_ action: GamepadAction) -> Bool {
        action == (activeBrand == .nintendoSwitch ? .contextAction : .secondaryAction)
    }
}
