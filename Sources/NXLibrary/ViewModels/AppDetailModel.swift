import AppKit
import NXLibraryCore
import Security

/// What an app's page shows, read when the page opens and never in a view's body: the bundle's facts (version,
/// category, developer from its signature), its size on disk, when it was last opened, and the Mac App Store's
/// description and screenshots when the store has the app.
@MainActor
final class AppDetailModel: ObservableObject {
    let app: MacApp
    @Published private(set) var version: String?
    @Published private(set) var category: String?
    @Published private(set) var developer: String?
    @Published private(set) var size: Int64?
    @Published private(set) var lastOpened: Date?
    @Published private(set) var listing: AppStoreListing?
    @Published private(set) var screenshots: [NSImage] = []

    init(app: MacApp) { self.app = app }

    /// `recent` is SwiftDeck's own record of the last time it opened the app.
    func load(recent: Date?) async {
        let url = app.url
        let facts = await Task.detached(priority: .userInitiated) { Self.readFacts(url) }.value
        version = facts.version
        category = AppFacts.category(facts.category)
        developer = facts.developer
        lastOpened = [facts.lastUsed, recent].compactMap { $0 }.max()
        size = await Task.detached(priority: .utility) { DirectorySize.bytes(at: url) }.value
        // macOS's own apps are not on the store; asking for them would only tell the store they are installed.
        guard AppFacts.place(of: url) != .system else { return }
        let country = Locale.current.region?.identifier.lowercased() ?? "us"
        guard let listing = await AppStoreLookup.listing(bundleID: app.bundleID, country: country) else { return }
        self.listing = listing
        if let name = listing.developer { developer = name }
        if category == nil { category = listing.genre }
        for url in listing.screenshots.prefix(4) {
            guard !Task.isCancelled, let data = await AppStoreLookup.image(url), let image = NSImage(data: data) else { continue }
            screenshots.append(image)
        }
    }

    nonisolated private static func readFacts(_ url: URL)
        -> (version: String?, category: String?, developer: String?, lastUsed: Date?) {
        let bundle = Bundle(url: url)
        let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let category = bundle?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String
        let copyright = bundle?.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
        let lastUsed = NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
        return (version, category, AppFacts.developer(certificate: signer(url)) ?? copyright, lastUsed)
    }

    /// The name on the app's signing certificate ("Developer ID Application: …"), nil when unsigned.
    nonisolated private static func signer(_ url: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let certificates = (info as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate],
              let leaf = certificates.first else { return nil }
        return SecCertificateCopySubjectSummary(leaf) as String?
    }
}
