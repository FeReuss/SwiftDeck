import NXLibraryCore
import SwiftUI

/// The status items of the home screens and of the bar over apps: the controller's battery (with a controller
/// glyph), the Mac's battery and the clock (Settings → Look: Clock, Clock format, Clock shows), in the theme's
/// colours. A battery that is not there (a Mac without one, a wired pad) is left out. The caller sets the text
/// font; `battery` is the battery glyphs' height.
struct StatusItemsView: View {
    @ObservedObject var settings: AppSettingsStore
    var battery: CGFloat
    var spacing: CGFloat = 14
    @ObservedObject private var batteries = BatteryMonitor.shared
    @ObservedObject private var pads = GameControllerService.shared
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: spacing) {
            if pads.isGamepadConnected, let pad = batteries.controller {
                HStack(spacing: spacing * 0.35) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: battery * 0.85, weight: .semibold))
                        .foregroundColor(SeleneTheme.ink75)
                    BatteryItem(status: pad, height: battery)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.format("Controller battery %@", [Self.percent(pad)]))
            }
            if let mac = batteries.mac {
                BatteryItem(status: mac, height: battery)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L10n.format("Mac battery %@", [Self.percent(mac)]))
            }
            if settings.settings.showClock {
                TimelineView(.everyMinute) { context in
                    HStack(spacing: spacing * 0.6) {
                        if settings.settings.clockContent == .timeAndDate {
                            Text(ClockText.date(context.date, locale: locale)).foregroundColor(SeleneTheme.ink75)
                        }
                        Text(ClockText.time(context.date, format: settings.settings.clockFormat, locale: locale))
                            .foregroundColor(SeleneTheme.ink)
                    }
                    .monospacedDigit()
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private static func percent(_ status: BatteryStatus) -> String {
        "\(status.level)%" + (status.pluggedIn ? " · " + L10n.text("Charging") : "")
    }
}

/// A battery and its percentage beside it (red below 20 % on battery), read at any size.
struct BatteryItem: View {
    let status: BatteryStatus
    let height: CGFloat

    var body: some View {
        HStack(spacing: height * 0.3) {
            BatteryGlyph(status: status, height: height)
            Text("\(status.level)%")
                .foregroundColor(status.tone == .low ? SeleneTheme.danger : SeleneTheme.ink75)
                .monospacedDigit()
        }
    }
}

/// A battery drawn as a console shows it: plugged in, a bolt over a green fill; on battery, a fill in the theme's
/// ink, red below 20 %. The bolt is dark where the fill runs under it.
struct BatteryGlyph: View {
    let status: BatteryStatus
    let height: CGFloat

    private var width: CGFloat { height * 2.05 }
    private var line: CGFloat { max(1, height * 0.09) }

    private var fill: Color {
        switch status.tone {
        case .charging: return SeleneTheme.success
        case .low: return SeleneTheme.danger
        case .normal: return SeleneTheme.ink
        }
    }

    var body: some View {
        let inner = CGSize(width: width - line * 4, height: height - line * 4)
        let level = CGFloat(status.level) / 100
        // A charge too small to see still shows a sliver.
        let filled = status.level == 0 ? 0 : max(inner.width * level, inner.height * 0.3)
        HStack(spacing: line * 0.6) {
            ZStack {
                RoundedRectangle(cornerRadius: height * 0.28, style: .continuous)
                    .strokeBorder(SeleneTheme.ink.opacity(0.55), lineWidth: line)
                ZStack(alignment: .leading) {
                    Color.clear
                    RoundedRectangle(cornerRadius: height * 0.16, style: .continuous)
                        .fill(fill)
                        .frame(width: filled)
                }
                .frame(width: inner.width, height: inner.height)
                if status.tone == .charging {
                    ZStack {
                        bolt.foregroundColor(SeleneTheme.ink)
                        bolt.foregroundColor(Color.black.opacity(0.8))
                            .mask(alignment: .leading) { Rectangle().frame(width: filled + line * 2) }
                    }
                    .frame(width: width, height: height)
                }
            }
            .frame(width: width, height: height)
            Capsule()
                .fill(SeleneTheme.ink.opacity(0.55))
                .frame(width: line * 1.6, height: height * 0.36)
        }
    }

    private var bolt: some View {
        Image(systemName: "bolt.fill").font(.system(size: height * 0.66, weight: .bold))
    }
}
