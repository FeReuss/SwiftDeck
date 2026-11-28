import CoreGraphics

/// What TV mode makes of an Accessibility element, from its role strings (`kAXRoleAttribute`,
/// `kAXSubroleAttribute`). Kept as strings so the rules are testable without a running app.
public enum AXRoles {
    static let textRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
    static let textSubroles: Set<String> = ["AXSearchField", "AXSecureTextField"]

    /// Controls the left stick can land on.
    static let navigableRoles: Set<String> = [
        "AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXComboBox",
        "AXTextField", "AXTextArea", "AXSearchField", "AXSlider", "AXIncrementor", "AXDisclosureTriangle",
        "AXRow", "AXColorWell", "AXSegmentedControl", "AXDockItem", "AXMenuBarItem",
    ]

    /// Browsers built on Chromium: they expose a page's links and fields to Accessibility only when an assistive
    /// app says it is there (`AXEnhancedUserInterface`), as VoiceOver does.
    public static let chromiumBrowsers: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.dev", "com.google.Chrome.canary",
        "org.chromium.Chromium", "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
    ]

    /// Names a window's Back button carries (its description, title or identifier), in the app's languages.
    static let backWords: Set<String> = ["back", "go back", "atrás", "volver", "retour", "précédent", "zurück",
                                         "indietro", "voltar", "返回", "后退", "上一页"]

    /// A button that goes back, for apps without a Back menu item (⌘[): its label is one of `backWords`, or one
    /// word of its identifier is "back" ("BackButton", "toolbar_back"; never "backupNow").
    public static func isBackButton(role: String?, labels: [String?], identifier: String?) -> Bool {
        guard role == "AXButton" else { return false }
        if let identifier, words(identifier).contains("back") { return true }
        return labels.compactMap { $0?.trimmingCharacters(in: .whitespaces).lowercased() }.contains(where: backWords.contains)
    }

    /// The words of an identifier, split at punctuation and at camel-case humps, lowercased.
    static func words(_ identifier: String) -> [String] {
        var words: [String] = []
        var current = ""
        for character in identifier {
            if !character.isLetter && !character.isNumber {
                if !current.isEmpty { words.append(current) }
                current = ""
            } else if character.isUppercase, let last = current.last, last.isLowercase {
                words.append(current)
                current = String(character)
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { words.append(current) }
        return words.map { $0.lowercased() }
    }

    /// A field that takes typing: the keyboard opens for it.
    public static func isTextInput(role: String?, subrole: String?) -> Bool {
        if let subrole, textSubroles.contains(subrole) { return true }
        guard let role else { return false }
        return textRoles.contains(role)
    }

    /// A control the focus can land on. A pressable group counts only while it is small next to its window, so
    /// a clickable page-sized container does not swallow the focus.
    public static func isNavigable(role: String?, subrole: String?, pressable: Bool, frame: CGRect,
                                   window: CGRect) -> Bool {
        guard frame.width >= 4, frame.height >= 4, frame.intersects(window) else { return false }
        if isTextInput(role: role, subrole: subrole) { return true }
        guard let role else { return false }
        if navigableRoles.contains(role) { return true }
        let small = frame.width * frame.height < window.width * window.height * 0.25
        return pressable && small && (role == "AXGroup" || role == "AXImage" || role == "AXStaticText"
            || role == "AXCell")
    }
}
