import Foundation

/// The clock's hours (Settings → Look → Clock format): as the region formats in use say, or forced to 12 or 24.
public enum ClockFormat: String, Codable, CaseIterable, Sendable {
    case automatic, twelveHour, twentyFourHour

    public var title: String {
        switch self {
        case .automatic: return L10n.text("Automatic")
        case .twelveHour: return L10n.text("12-hour")
        case .twentyFourHour: return L10n.text("24-hour")
        }
    }

    var hourCycle: Locale.HourCycle? {
        switch self {
        case .automatic: return nil
        case .twelveHour: return .oneToTwelve
        case .twentyFourHour: return .zeroToTwentyThree
        }
    }
}

/// What the clock shows (Settings → Look → Clock shows): the time alone, or the date before it.
public enum ClockContent: String, Codable, CaseIterable, Sendable {
    case time, timeAndDate

    public var title: String {
        switch self {
        case .time: return L10n.text("Time only")
        case .timeAndDate: return L10n.text("Time and date")
        }
    }
}

/// The clock's text on the home screens and over apps, in the region formats in use.
public enum ClockText {
    /// The hours and minutes, with AM/PM where the format has it.
    public static func time(_ date: Date, format: ClockFormat, locale: Locale, timeZone: TimeZone = .current) -> String {
        date.formatted(Date.FormatStyle(locale: hours(format, in: locale), timeZone: timeZone).hour().minute())
    }

    /// The short date shown before the time: weekday, day and month.
    public static func date(_ date: Date, locale: Locale, timeZone: TimeZone = .current) -> String {
        date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.abbreviated).day().month(.abbreviated))
    }

    private static func hours(_ format: ClockFormat, in locale: Locale) -> Locale {
        guard let cycle = format.hourCycle else { return locale }
        var components = Locale.Components(locale: locale)
        components.hourCycle = cycle
        return Locale(components: components)
    }
}

/// The Mac's battery as the status items draw it.
public struct BatteryStatus: Equatable, Sendable {
    /// 0–100.
    public let level: Int
    /// On the power adapter: charging, or held full or at its charge limit.
    public let pluggedIn: Bool

    public init(level: Int, pluggedIn: Bool) {
        self.level = min(max(level, 0), 100)
        self.pluggedIn = pluggedIn
    }

    /// Below this, on battery, it turns red.
    public static let lowLevel = 20

    public enum Tone: Equatable, Sendable {
        /// Plugged in: a bolt over a green fill.
        case charging
        /// On battery below `lowLevel`: red, with the percentage.
        case low
        /// On battery: the percentage over the theme's ink.
        case normal
    }

    public var tone: Tone {
        if pluggedIn { return .charging }
        return level < Self.lowLevel ? .low : .normal
    }

    /// The charge as `IOPowerSources` reports it: current against maximum capacity (percent on Apple silicon).
    public init?(current: Int?, maximum: Int?, pluggedIn: Bool) {
        guard let current, let maximum, maximum > 0 else { return nil }
        self.init(level: Int((Double(current) / Double(maximum) * 100).rounded()), pluggedIn: pluggedIn)
    }
}
