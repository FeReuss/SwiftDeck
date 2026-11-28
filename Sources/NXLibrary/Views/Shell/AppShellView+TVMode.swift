import AppKit
import NXLibraryCore
import SwiftUI

/// TV mode's start (docs/tv-mode/PLAN.md): the Mac's apps, the session that drives them, the controller driver
/// and the frame drawn over them. Off, nothing of it runs and Arcane behaves as before.
extension AppShellView {
    func startTVMode() {
        tvModeAtLaunch = settings.settings.tvMode
        GameControllerService.shared.tvMode = tvModeAtLaunch
        ControllerHaptics.shared.isEnabled = settings.settings.controllerVibration
        // A Dock SwiftDeck hid before a crash, or with TV mode now off, comes back as the player had it.
        guard tvModeAtLaunch else { return DockAutohide.system.restore() }
        if settings.settings.tvHideDock { DockAutohide.system.engage() } else { DockAutohide.system.restore() }
        macApps.gameLocations = { [weak settings] in settings?.settings.tvGameLocations ?? [] }
        macApps.refresh(excluding: viewModel.gameBundleIDs)
        desktop.configure(settings: settings, catalog: macApps)
        desktop.isLibraryGame = { [weak viewModel] bundleID in viewModel?.gameBundleIDs.contains(bundleID) == true }
        desktop.isOwnDialogOpen = {
            NSApp.modalWindow != nil || NSApp.keyWindow?.isSheet == true || NSApp.keyWindow?.attachedSheet != nil
                || NSApp.mainWindow?.attachedSheet != nil
        }
        desktop.isGameLaunching = { [weak viewModel] in
            viewModel?.launchOverlay != nil || viewModel?.launchingGameId != nil
        }
        desktop.onGoHome = { [weak router] in
            LibraryWindow.show()
            router?.closeMenu()
            router?.showTVHome()
        }
        shellKeyboard.opensByItself = { [weak settings] in
            settings?.settings.tvAutoKeyboard == true && GameControllerService.shared.isGamepadConnected
        }
        shellKeyboard.isBlocked = { nativeMenus.isTracking || nativeDialogOwnsInput }
        shellKeyboard.start()
        desktopDriver.start(session: desktop)
        desktopOverlay.start(session: desktop) { [desktop, settings, localization] in
            AnyView(DesktopOverlayView(session: desktop, settings: settings)
                .environment(\.locale, localization.context.formatLocale)
                .environment(\.nxAppLocale, localization.context))
        }
    }
}
