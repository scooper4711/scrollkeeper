import Foundation

/// Reads the library listing and product details, and prepares downloads, through DriveThruRPG's library API.
public struct DriveThruCatalogClient: Sendable {
    /// A listing page can take a minute to answer.
    static let pageTimeout: TimeInterval = 120
    /// How long to wait before asking again when DriveThruRPG is busy and doesn't say how long.
    static let busyDelays: [TimeInterval] = [15, 30]
    /// The longest `Retry-After` honored; a longer one counts as busy.
    static let longestRetryAfter: TimeInterval = 120
    /// How often, and how many times, a download being prepared is checked.
    static let preparePollInterval: TimeInterval = 2
    static let preparePollLimit = 60

    private let http: HTTPClient
    private let session: DriveThruSession
    private let endpoints: DriveThruEndpoints
    private let timing: SessionTiming

    public init(
        http: HTTPClient,
        session: DriveThruSession,
        endpoints: DriveThruEndpoints = .standard,
        timing: SessionTiming = .live
    ) {
        self.http = http
        self.session = session
        self.endpoints = endpoints
        self.timing = timing
    }

    /// One page of the library, oldest order first; a page shorter than `DriveThruEndpoints.pageSize` is the last.
    /// Pages start at 1. Items that can't be read at all are counted in `unreadable`.
    func fetchPage(_ number: Int) async throws -> DriveThruPage {
        let operation = "Loading DriveThruRPG library page \(number)"
        let query = [
            ("getChecksum", "1"), ("getFilters", "1"), ("page", String(number)),
            ("pageSize", String(DriveThruEndpoints.pageSize)), ("library", "true"), ("archived", "0")
        ].map { URLQueryItem(name: $0.0, value: $0.1) }
        var request = URLRequest(url: endpoints.apiURL("order_products", query: query))
        request.timeoutInterval = Self.pageTimeout
        let response = try await sendSignedIn(request, operation: operation)
        guard let items = try? DriveThruJSON.decode([Lossy<DriveThruOrderProduct>].self, from: response.data) else {
            throw DriveThruError.unexpectedResponse(operation: operation)
        }
        // An item without its identifiers would give package identifiers that collide.
        let readable = items.compactMap(\.wrapped).filter(\.isIdentified)
        return DriveThruPage(number: number, items: readable, unreadable: items.count - readable.count)
    }

    /// A product's details, or nil when DriveThruRPG has none to show (a product taken off sale answers 403 or 404).
    func fetchProduct(_ productID: String) async throws -> DriveThruProductRecord? {
        let operation = "Loading DriveThruRPG product \(productID)"
        let response = try await sendRespectingLimits(Self.acceptingJSON(endpoints.apiURL("products/\(productID)")),
                                                      operation: operation)
        if [403, 404, 410].contains(response.statusCode) {
            return nil
        }
        let valid = try response.validatedByDriveThru(operation: operation)
        guard let product = try? DriveThruJSON.decode(DriveThruProductRecord.self, from: valid.data) else {
            throw DriveThruError.unexpectedResponse(operation: operation)
        }
        return product
    }

    /// The address the file downloads from: asks DriveThruRPG to prepare it (watermarking it for the customer),
    /// then checks every two seconds until it is ready.
    public func downloadURL(for location: DriveThruFileLocation, name: String) async throws -> URL {
        var preparation = try await requestPreparation(location, step: "prepare")
        var checks = 0
        while preparation.isPreparing {
            guard checks < Self.preparePollLimit else { throw DriveThruError.downloadNotReady(name: name) }
            checks += 1
            await timing.sleep(Self.preparePollInterval)
            try Task.checkCancellation()
            preparation = try await requestPreparation(location, step: "check")
        }
        guard let url = URL(string: preparation.url), url.scheme == "https" else {
            throw DriveThruError.unexpectedResponse(operation: "Preparing \(name) for download")
        }
        return url
    }

    private func requestPreparation(
        _ location: DriveThruFileLocation, step: String
    ) async throws -> DriveThruPreparation {
        let operation = "Preparing the DriveThruRPG download"
        let query = [("siteId", DriveThruEndpoints.siteID), ("index", location.fileIndex), ("getChecksum", "1")]
            .map { URLQueryItem(name: $0.0, value: $0.1) }
        let url = endpoints.apiURL("order_products/\(location.orderProductID)/\(step)", query: query)
        let response = try await sendSignedIn(URLRequest(url: url), operation: operation)
        guard let preparation = try? DriveThruJSON.decode(DriveThruPreparation.self, from: response.data) else {
            throw DriveThruError.unexpectedResponse(operation: operation)
        }
        return preparation
    }

    /// Sends the request with the session's token, renewing it once when DriveThruRPG rejects it.
    private func sendSignedIn(_ request: URLRequest, operation: String) async throws -> HTTPResponse {
        let token = try await session.token()
        var response = try await sendRespectingLimits(Self.signed(request, token: token), operation: operation)
        if response.statusCode == 401 {
            let renewed = try await session.renewedToken(replacing: token)
            response = try await sendRespectingLimits(Self.signed(request, token: renewed), operation: operation)
        }
        return try response.validatedByDriveThru(operation: operation)
    }

    /// Sends the request, waiting and asking again while DriveThruRPG is busy. Throws `busy` when it stays so.
    private func sendRespectingLimits(_ request: URLRequest, operation: String) async throws -> HTTPResponse {
        for delay in Self.busyDelays {
            let response = try await http.send(request)
            guard Self.isBusy(response) else { return response }
            let wait = Self.retryAfter(response) ?? delay
            guard wait <= Self.longestRetryAfter else { throw DriveThruError.busy(operation: operation) }
            await timing.sleep(wait)
            try Task.checkCancellation()
        }
        let response = try await http.send(request)
        guard !Self.isBusy(response) else { throw DriveThruError.busy(operation: operation) }
        return response
    }

    private static func isBusy(_ response: HTTPResponse) -> Bool {
        response.statusCode == 429 || response.statusCode == 503
    }

    /// The seconds of a `Retry-After` header; nil when there is none or it gives a date.
    private static func retryAfter(_ response: HTTPResponse) -> TimeInterval? {
        response.headers["retry-after"].flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
    }

    private static func acceptingJSON(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Without `Accept: application/json` the API answers in another form (JSON:API, `data` and `included`).
    private static func signed(_ request: URLRequest, token: String) -> URLRequest {
        var signed = request
        signed.setValue("application/json", forHTTPHeaderField: "Accept")
        signed.setValue(token, forHTTPHeaderField: "Authorization")
        return signed
    }
}

/// The answer of `prepare` and `check`.
private struct DriveThruPreparation: Decodable {
    let status: String?
    let url: String

    enum CodingKeys: String, CodingKey { case status, url }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = container.lenient(String.self, .status)
        url = container.lenient(String.self, .url) ?? ""
    }

    var isPreparing: Bool { status?.hasPrefix("Preparing") == true || (url.isEmpty && status != nil) }
}

/// One page of the listing.
struct DriveThruPage: Sendable, Equatable {
    var number: Int
    var items: [DriveThruOrderProduct]
    /// Items that were not even objects; a sync that met any doesn't drop what it didn't see.
    var unreadable: Int
}

/// Where one file of an order product is: what `prepare` needs. Kept in the entitlement's `filePath` as
/// `order_products/<orderProductId>/files/<index>`.
public struct DriveThruFileLocation: Sendable, Equatable {
    public var orderProductID: String
    public var fileIndex: String

    public init(orderProductID: String, fileIndex: String) {
        self.orderProductID = orderProductID
        self.fileIndex = fileIndex
    }

    /// Reads a path written by `path`; nil for any other.
    public init?(path: String) {
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 4, parts[0] == "order_products", parts[2] == "files",
              !parts[1].isEmpty, !parts[3].isEmpty
        else { return nil }
        self.init(orderProductID: parts[1], fileIndex: parts[3])
    }

    public var path: String { "order_products/\(orderProductID)/files/\(fileIndex)" }
}
