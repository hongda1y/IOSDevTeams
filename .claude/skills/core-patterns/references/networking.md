# Networking (`Core/Networking/`)

One client for the whole app. Repositories build `Endpoint`s and call `APIClient.send`; only
`HTTPAPIClient` knows about `URLSession`, headers, status codes, retries and tokens.

## `APIClient`, `Endpoint`, configuration (`Core/Networking/APIClient.swift`)
```swift
import Foundation

nonisolated protocol APIClient: Sendable {
    func send<Response: Decodable & Sendable>(_ endpoint: Endpoint<Response>) async throws -> Response
}

/// Supplies and refreshes the access token (see auth.md). `nil` provider = no auth.
nonisolated protocol AuthTokenProvider: Sendable {
    /// The current access token, or `nil` when signed out.
    func accessToken() async throws -> String?
    /// A new access token after a 401. Throws `RepositoryError.unauthorized` when that fails.
    func refreshAccessToken() async throws -> String
}

nonisolated struct Endpoint<Response: Decodable & Sendable>: Sendable {
    nonisolated enum Method: String, Sendable {
        case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
    }

    var method: Method = .get
    /// Relative to the base URL, no leading slash: "v1/favorites". IDs only — never emails,
    /// phone numbers or other personal data (paths are logged).
    var path: String
    var query: [URLQueryItem] = []
    var body: Data?
    var requiresAuth = true
}

/// For endpoints that return no body (204) or a body we don't need.
nonisolated struct EmptyResponse: Decodable, Sendable {}

nonisolated extension Endpoint {
    /// An endpoint with a JSON body.
    static func json<Body: Encodable>(
        _ method: Method, _ path: String, body: Body, requiresAuth: Bool = true
    ) throws -> Endpoint {
        Endpoint(method: method, path: path, body: try JSONCoding.encoder().encode(body),
                 requiresAuth: requiresAuth)
    }
}

nonisolated struct APIConfiguration: Sendable {
    /// `nil` when the `APIBaseURL` Info.plist key is empty — no backend yet.
    let baseURL: URL?

    init(baseURL: URL?) {
        self.baseURL = baseURL
    }

    init(bundle: Bundle = .main) {
        let raw = (bundle.object(forInfoDictionaryKey: "APIBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        baseURL = raw.isEmpty ? nil : URL(string: raw)
    }
}

nonisolated enum JSONCoding {
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) {
                return date
            }
            if let date = try? Date.ISO8601FormatStyle().parse(text) {
                return date
            }
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 date")
            )
        }
        return decoder
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
```
- Dates follow the spec; ISO 8601 with or without fractional seconds is the default. A spec
  that uses Unix timestamps or another format → change `JSONCoding` once, not per DTO.
- Field names: explicit `CodingKeys` per DTO (matches the spec, survives renames) — not
  `keyDecodingStrategy`.
- A new coder per call, because `JSONDecoder` isn't `Sendable` on iOS 15.

## `HTTPAPIClient` (`Core/Networking/HTTPAPIClient.swift`)
```swift
import Foundation
import os

nonisolated enum Log {
    static let network = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app", category: "network")
}

nonisolated struct HTTPAPIClient: APIClient {
    private let configuration: APIConfiguration
    private let session: URLSession
    private let auth: (any AuthTokenProvider)?
    private let maxRetries: Int

    /// Tests pass a `URLSession` whose configuration has a stub `URLProtocol`.
    init(
        configuration: APIConfiguration,
        session: URLSession = .shared,
        auth: (any AuthTokenProvider)? = nil,
        maxRetries: Int = 2
    ) {
        self.configuration = configuration
        self.session = session
        self.auth = auth
        self.maxRetries = maxRetries
    }

    @concurrent
    func send<Response: Decodable & Sendable>(_ endpoint: Endpoint<Response>) async throws -> Response {
        var attempt = 0
        var refreshedToken = false
        while true {
            let request = try await makeRequest(endpoint)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch {
                let mapped = try RepositoryError.map(error)
                if mapped == .offline, canRetry(endpoint, attempt: attempt) {
                    attempt += 1
                    try await backOff(attempt)
                    continue
                }
                throw mapped
            }
            guard let http = response as? HTTPURLResponse else { throw RepositoryError.unknown }
            Log.network.debug("""
                \(endpoint.method.rawValue, privacy: .public) \(endpoint.path, privacy: .public) \
                → \(http.statusCode, privacy: .public)
                """)

            if http.statusCode == 401, endpoint.requiresAuth, let auth, !refreshedToken {
                refreshedToken = true
                _ = try await auth.refreshAccessToken()
                continue
            }
            if let error = RepositoryError.from(status: http.statusCode, code: Self.errorCode(in: data)) {
                if Self.isTransient(error), canRetry(endpoint, attempt: attempt) {
                    attempt += 1
                    try await backOff(attempt)
                    continue
                }
                throw error
            }
            return try decode(Response.self, from: data, endpoint: endpoint)
        }
    }

    private func makeRequest<R>(_ endpoint: Endpoint<R>) async throws -> URLRequest {
        guard let baseURL = configuration.baseURL else { throw RepositoryError.notConfigured }
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(endpoint.path), resolvingAgainstBaseURL: false
        ) else { throw RepositoryError.unknown }
        if !endpoint.query.isEmpty { components.queryItems = endpoint.query }
        guard let url = components.url else { throw RepositoryError.unknown }

        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = endpoint.method.rawValue
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = endpoint.body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if endpoint.requiresAuth, let auth, let token = try await auth.accessToken() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func decode<R: Decodable>(_ type: R.Type, from data: Data, endpoint: Endpoint<R>) throws -> R {
        if data.isEmpty, let empty = EmptyResponse() as? R { return empty }
        do {
            return try JSONCoding.decoder().decode(R.self, from: data)
        } catch {
            Log.network.error("""
                Decoding \(String(describing: R.self), privacy: .public) from \
                \(endpoint.path, privacy: .public) failed: \(String(describing: error), privacy: .private)
                """)
            throw RepositoryError.decoding
        }
    }

    /// Only idempotent reads are retried — never a POST that might have gone through.
    private func canRetry<R>(_ endpoint: Endpoint<R>, attempt: Int) -> Bool {
        endpoint.method == .get && attempt < maxRetries
    }

    private static func isTransient(_ error: RepositoryError) -> Bool {
        switch error {
        case .offline, .rateLimited, .server: true
        default: false
        }
    }

    private func backOff(_ attempt: Int) async throws {
        try await Task.sleep(nanoseconds: UInt64(attempt) * 500_000_000)
    }

    /// The server's error code, if the body is `{"code": "..."}`. // API-PENDING: error body shape
    private static func errorCode(in data: Data) -> String? {
        struct ErrorBody: Decodable { let code: String? }
        return (try? JSONDecoder().decode(ErrorBody.self, from: data))?.code
    }
}
```
- **`@concurrent`** keeps the request, decoding and retries off the caller's actor (the UI
  calls repositories from the main actor). See `concurrency.md`.
- One token refresh per request; a second 401 is `.unauthorized`.
- Logs: method, path, status — `.public`. Never headers, bodies, tokens or query values; the
  decoding error is `.private` (visible in Xcode, redacted on devices).
- No `URLSession.shared` delegate tricks, certificate pinning or custom caches unless the plan
  asks; pinning is a Security-level-`high` decision for the plan.

## Endpoints and DTOs per feature
```swift
import Foundation

// Core/Networking/Endpoints/FavoritesAPI.swift
nonisolated enum FavoritesAPI {
    // API-PENDING: paths and shapes not confirmed by the backend yet
    static func list() -> Endpoint<FavoritesListDTO> {
        Endpoint(path: "v1/favorites")
    }

    static func detail(id: Favorite.ID) -> Endpoint<FavoriteDTO> {
        Endpoint(path: "v1/favorites/\(id.uuidString)")
    }

    static func add(title: String) throws -> Endpoint<FavoriteDTO> {
        try .json(.post, "v1/favorites", body: NewFavoriteDTO(title: title))
    }

    static func remove(id: Favorite.ID) -> Endpoint<EmptyResponse> {
        Endpoint(method: .delete, path: "v1/favorites/\(id.uuidString)")
    }
}

// Core/Networking/DTOs/FavoriteDTO.swift
nonisolated struct FavoritesListDTO: Decodable, Sendable {
    let items: [FavoriteDTO]
}

nonisolated struct FavoriteDTO: Decodable, Sendable {
    let id: String
    let title: String
    let addedAt: Date

    nonisolated enum CodingKeys: String, CodingKey {
        case id, title
        case addedAt = "added_at"
    }
}

nonisolated struct NewFavoriteDTO: Encodable, Sendable {
    let title: String
}

nonisolated extension FavoriteDTO {
    func toDomain() throws -> Favorite {
        guard let id = UUID(uuidString: id) else { throw RepositoryError.decoding }
        return Favorite(id: id, title: title, addedAt: addedAt)
    }
}
```
- One `<Feature>API` enum per feature; one `// API-PENDING: <what is unknown>` per provisional
  endpoint or DTO. With a spec (`ready`), copy paths, names, optionality and error codes exactly.
- DTO fields the spec marks optional are optional; `toDomain()` decides defaults or throws
  `.decoding` — the domain model doesn't become optional-everywhere.
- Mapping is `toDomain()` on the DTO, inside `Core/` — the only place DTO and domain meet.

## Pagination
The plan's API contract says which kind (cursor, page number, none). Cursor version:
```swift
import Foundation

nonisolated struct Page<Item: Sendable>: Sendable {
    let items: [Item]
    /// `nil` on the last page.
    let nextCursor: String?
}

nonisolated struct FavoritesPageDTO: Decodable, Sendable {
    let items: [FavoriteDTO]
    let nextCursor: String?

    nonisolated enum CodingKeys: String, CodingKey {
        case items
        case nextCursor = "next_cursor"
    }
}

nonisolated extension FavoritesAPI {
    static func page(after cursor: String?, limit: Int = 30) -> Endpoint<FavoritesPageDTO> {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        return Endpoint(path: "v1/favorites", query: query)
    }
}

nonisolated extension FavoritesPageDTO {
    func toDomain() throws -> Page<Favorite> {
        Page(items: try items.map { try $0.toDomain() }, nextCursor: nextCursor)
    }
}
```
The protocol method is then `func favorites(after cursor: String?) async throws -> Page<Favorite>`,
and the mock pages through `SampleData` the same way.

## Uploads and downloads
- Files: `session.upload(for:from:)` / `session.download(for:)` (both iOS 15 async). Multipart
  bodies are built in `Core/Networking/Multipart.swift`, never in repositories.
- Large images: download to a file and downsample (`CGImageSourceCreateThumbnailAtIndex`);
  don't hold full-size `Data` in memory.

## Testing seam
`HTTPAPIClient(configuration:session:)` takes a `URLSession`, so ios-test-engineer can build
one from `URLSessionConfiguration.ephemeral` with `protocolClasses = [StubURLProtocol.self]` and
test status mapping, retries, the 401 refresh and decoding without a server. Keep that
initializer; don't reach for `URLSession.shared` anywhere else.
