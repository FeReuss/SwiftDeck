import Foundation

/// What an app's page says about it from its own bundle: who made it, where it lives, its category, and whether
/// SwiftDeck may move it to the Trash.
public enum AppFacts {
    /// Where an app is installed.
    public enum Place: Equatable, Sendable {
        /// Part of macOS (`/System`): it cannot be removed.
        case system
        /// `/Applications` and folders inside it.
        case applications
        /// `~/Applications`.
        case user
        case other
    }

    public static func place(of url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Place {
        let path = url.standardizedFileURL.path
        if path.hasPrefix("/System/") { return .system }
        if path.hasPrefix("/Applications/") { return .applications }
        if path.hasPrefix(home.standardizedFileURL.path + "/Applications/") { return .user }
        return .other
    }

    /// Only an app outside macOS itself can go to the Trash.
    public static func canUninstall(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        place(of: url, home: home) != .system
    }

    /// The developer from the signing certificate's name ("Developer ID Application: Google LLC (EQHXZ8M8AV)" →
    /// "Google LLC"); Apple's own certificates name Apple. Nil for an unsigned or ad hoc app.
    public static func developer(certificate: String?) -> String? {
        guard let name = certificate?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
        if ["Software Signing", "Apple Mac OS Application Signing", "Apple Code Signing Certification Authority"]
            .contains(name) || name.hasPrefix("Apple ") && !name.contains(":") {
            return "Apple"
        }
        guard let colon = name.firstIndex(of: ":") else { return name }
        var developer = name[name.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        if developer.hasSuffix(")"), let open = developer.lastIndex(of: "(") {
            developer = developer[..<open].trimmingCharacters(in: .whitespaces)
        }
        return developer.isEmpty ? nil : developer
    }

    /// `public.app-category.developer-tools` → "Developer Tools".
    public static func category(_ type: String?) -> String? {
        guard let type, let last = type.split(separator: ".").last, !last.isEmpty else { return nil }
        return last.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}
