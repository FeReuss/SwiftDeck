import GameController
import SwiftUI

/// The controller's battery, as a console's status bar shows it: a battery glyph and the percentage, read once a
/// minute (and when the controller changes). Nothing for a wired pad or one that reports no battery.
struct ControllerBatteryView: View {
    @ObservedObject private var controller = GameControllerService.shared
    var size: CGFloat = 13

    var body: some View {
        TimelineView(.everyMinute) { _ in
            if controller.isGamepadConnected,
               let battery = (GCController.current ?? GCController.controllers().first)?.battery,
               battery.batteryState != .unknown {
                let level = Int((battery.batteryLevel * 100).rounded())
                HStack(spacing: 4) {
                    Image(systemName: Self.symbol(level: level, charging: battery.batteryState != .discharging))
                        .foregroundColor(level <= 15 && battery.batteryState == .discharging ? SeleneTheme.danger
                                         : SeleneTheme.ink)
                    Text("\(level)%")
                        .foregroundColor(SeleneTheme.ink75)
                }
                .font(.system(size: size, weight: .semibold))
                .accessibilityElement(children: .combine)
            }
        }
    }

    static func symbol(level: Int, charging: Bool) -> String {
        if charging { return "battery.100percent.bolt" }
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }
}
