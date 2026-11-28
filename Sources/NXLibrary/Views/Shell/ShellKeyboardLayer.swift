import NXLibraryCore
import SwiftUI

/// The shell's on-screen keyboard (`ShellKeyboardModel`) over whatever screen holds the focused field: at the
/// bottom (at the top when the field is in the lower half), with its own button hints over a dark band that hides
/// the screen's.
struct ShellKeyboardLayer: View {
    @ObservedObject var model: ShellKeyboardModel
    @ObservedObject var settings: AppSettingsStore
    @ObservedObject private var controller = GameControllerService.shared
    @Environment(\.seleneCanvas) private var canvas

    private var nintendo: Bool {
        DesktopButton.nintendoPrompts(style: settings.settings.buttonNames,
                                      connected: ConnectedPad(connected: controller.isGamepadConnected,
                                                              brand: controller.activeBrand))
    }

    var body: some View {
        ZStack {
            if model.isOpen {
                VStack(spacing: 0) {
                    if !model.atTop { Spacer(minLength: 0) }
                    OnScreenKeyboardView(keyboard: model.keyboard)
                        .frame(width: canvas.u(1100))
                        .padding(.top, model.atTop ? canvas.u(60) : 0)
                        .padding(.bottom, model.atTop ? 0 : canvas.u(150))
                    if model.atTop { Spacer(minLength: 0) }
                }
                .transition(.move(edge: model.atTop ? .top : .bottom).combined(with: .opacity))
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack(alignment: .bottom) {
                        LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                            .frame(height: canvas.u(150))
                        SeleneHintsBar(left: [], right: hints, bottom: SeleneBottomScrim.hintsBottom)
                    }
                }
                .transition(.opacity)
            }
        }
        .environment(\.seleneButtonNames, settings.settings.buttonNames)
        .animation(SeleneTheme.quick, value: model.isOpen)
        .allowsHitTesting(false)
    }

    private var hints: [HintItem] {
        let prompt = { (button: DesktopButton) in button.prompt(nintendo: nintendo) }
        return [HintItem(prompt(.confirm), L10n.text("Type")), HintItem(prompt(.cancel), L10n.text("Delete")),
                HintItem(prompt(.context), L10n.text("Space")), HintItem(prompt(.rt), L10n.text("Enter")),
                HintItem(prompt(.back), L10n.text("Close"))]
    }
}
