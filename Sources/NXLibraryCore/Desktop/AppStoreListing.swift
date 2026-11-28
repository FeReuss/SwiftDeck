import Foundation

/// What the Mac App Store says about an installed app, for its page in SwiftDeck: description, developer,
/// screenshots. Apps that are not on the store (Apple's own, most downloads) have none, and their page shows
/// what the bundle says.
public struct AppStoreListing: Codable, Equatable, Sendable {
    public let name: String
    public let developer: String?
    public let description: String?
    public let screenshots: [URL]
    public let artwork: URL?
    public let genre: String?
    public let rating: Double?

    public init(name: String, developer: String?, description: String?, screenshots: [URL], artwork: URL?,
                genre: String?, rating: Double?) {
        self.name = name
        self.developer = developer
        self.description = description
        self.screenshots = screenshots
        self.artwork = artwork
        self.genre = genre
        self.rating = rating
    }
}

/// The store's public lookup by bundle ID (`itunes.apple.com/lookup`). Only the bundle ID and the region leave
/// the Mac. Answers are kept a week on disk, a miss included, and read from there without the network; a failed
/// request is never kept as a miss.
public enum AppStoreLookup {
    public static let host = "itunes.apple.com"
    /// Screenshots and artwork come only from Apple's image servers.
    public static let imageHostSuffix = ".mzstatic.com"
    static let lifetime: TimeInterval = 7 * 24 * 3600
    static let limit = 512 * 1024
    public static let imageLimit = 8 * 1024 * 1024

    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }()

    public static func url(bundleID: String, country: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/lookup"
        components.queryItems = [URLQueryItem(name: "bundleId", value: bundleID),
                                 URLQueryItem(name: "entity", value: "macSoftware"),
                                 URLQueryItem(name: "country", value: country)]
        return components.url
    }

    /// The listing of the first macOS result whose bundle ID matches; nil when the store has none.
    public static func parse(_ data: Data, bundleID: String) -> AppStoreListing? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return nil }
        guard let item = results.first(where: { ($0["bundleId"] as? String) == bundleID }),
              let name = item["trackName"] as? String else { return nil }
        func image(_ value: Any?) -> URL? {
            guard let text = value as? String, let url = URL(string: text), url.scheme == "https",
                  url.host?.hasSuffix(imageHostSuffix) == true else { return nil }
            return url
        }
        let shots = (item["screenshotUrls"] as? [String] ?? []).compactMap(image)
        let text = (item["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AppStoreListing(name: name, developer: item["artistName"] as? String ?? item["sellerName"] as? String,
                               description: text?.isEmpty == false ? text : nil,
                               screenshots: Array(shots.prefix(6)),
                               artwork: image(item["artworkUrl512"]) ?? image(item["artworkUrl100"]),
                               genre: item["primaryGenreName"] as? String,
                               rating: item["averageUserRating"] as? Double)
    }

    /// A cached answer: `.some(nil)` is a kept miss, nil means ask the store.
    static func cached(_ bundleID: String, directory: URL, now: Date) -> AppStoreListing?? {
        let file = directory.appendingPathComponent(fileName(bundleID))
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let date = attributes[.modificationDate] as? Date, now.timeIntervalSince(date) < lifetime,
              let data = try? Data(contentsOf: file) else { return nil }
        if data.isEmpty { return .some(nil) }
        return (try? JSONDecoder().decode(AppStoreListing.self, from: data)).map { .some($0) } ?? nil
    }

    static func keep(_ listing: AppStoreListing?, for bundleID: String, directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = listing.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        try? data.write(to: directory.appendingPathComponent(fileName(bundleID)), options: .atomic)
    }

    static func fileName(_ bundleID: String) -> String {
        bundleID.replacingOccurrences(of: "/", with: "_") + ".json"
    }

    /// The store's listing, from the cache or the network; nil without one (or offline with nothing kept).
    public static func listing(bundleID: String, country: String,
                               directory: URL = AppData.cacheRoot.appendingPathComponent("appstore"),
                               now: Date = Date()) async -> AppStoreListing? {
        if let kept = cached(bundleID, directory: directory, now: now) { return kept }
        guard let url = url(bundleID: bundleID, country: country) else { return nil }
        var request = URLRequest(url: url)
        request.setValue(AppIdentity.userAgent(), forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await BoundedDownload.data(for: request, session: session, limit: limit),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let listing = parse(data, bundleID: bundleID)
        keep(listing, for: bundleID, directory: directory)
        return listing
    }

    /// One screenshot or artwork image, only from Apple's image servers.
    public static func image(_ url: URL) async -> Data? {
        guard url.scheme == "https", url.host?.hasSuffix(imageHostSuffix) == true else { return nil }
        guard let (data, response) = try? await BoundedDownload.data(for: URLRequest(url: url), session: session,
                                                                     limit: imageLimit),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}
