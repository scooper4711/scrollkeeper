import Foundation

/// Where DriveThruRPG's library API and images live.
public struct DriveThruEndpoints: Sendable, Equatable {
    public var api: URL
    public var images: URL

    public init(api: URL, images: URL) {
        self.api = api
        self.images = images
    }

    public static let standard = DriveThruEndpoints(
        api: webURL("https://api.drivethrurpg.com/api/vBeta/"),
        images: webURL("https://api.drivethrurpg.com/images/")
    )

    /// DriveThruRPG's site among the OneBookShelf stores; downloads name it.
    static let siteID = "10"
    /// The listing gives at most fifty items a page.
    static let pageSize = 50

    /// `path` below the API, with `query`.
    func apiURL(_ path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: api.appending(path: path), resolvingAgainstBaseURL: false)
            ?? URLComponents()
        components.queryItems = query.isEmpty ? nil : query
        return components.url ?? api
    }

    /// The address of an image path such as `5549/587993.webp`; empty for an empty path.
    func imageAddress(_ path: String) -> String {
        path.isEmpty ? "" : images.appending(path: path).absoluteString
    }

    /// Builds a URL from a constant address without force-unwrapping.
    private static func webURL(_ address: String) -> URL {
        URL(string: address) ?? URL(filePath: "/")
    }
}
