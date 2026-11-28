import Foundation

/// TV mode hides the Dock with macOS's own setting ("Automatically hide and show the Dock") while SwiftDeck runs:
/// the Dock otherwise slides over the app on screen, and an app's window cannot be kept off it. The player's own
/// choice comes back when SwiftDeck quits; a marker remembers that SwiftDeck changed it, so a crash is put right
/// at the next launch. A Dock that already hid by itself is never touched, and one the player shows again while
/// SwiftDeck runs is left as they set it.
public struct DockAutohide {
    public static let markerKey = "SwiftDeck_DockAutohideChanged"

    /// The Dock's setting now.
    public var isOn: () -> Bool
    /// Writes the setting; the Dock reads it when it starts, so this restarts it.
    public var apply: (Bool) -> Void
    /// Where the marker lives (the app's own preferences).
    public var marker: UserDefaults

    public init(isOn: @escaping () -> Bool, apply: @escaping (Bool) -> Void, marker: UserDefaults) {
        self.isOn = isOn
        self.apply = apply
        self.marker = marker
    }

    /// Hides the Dock now, unless it already hides by itself.
    public func engage() {
        guard !isOn() else { return }
        marker.set(true, forKey: Self.markerKey)
        apply(true)
    }

    /// Puts the Dock back as the player had it, if SwiftDeck changed it.
    public func restore() {
        guard marker.bool(forKey: Self.markerKey) else { return }
        marker.removeObject(forKey: Self.markerKey)
        if isOn() { apply(false) }
    }
}
