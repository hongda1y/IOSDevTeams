# Sign-in tokens, Keychain and refresh (`Core/Auth/`)

Use this when CLAUDE.md "Security level" is `high` or the plan has sign-in. Tokens live only in
the Keychain, are attached by `HTTPAPIClient`, and are refreshed **once** when several requests
get a 401 at the same moment.

## Tokens and the Keychain (`Core/Auth/KeychainTokenStore.swift`)
```swift
import Foundation
import Security

nonisolated struct AuthTokens: Codable, Equatable, Sendable {
    var accessToken: String
    var refreshToken: String
    /// When the access token expires, if the server says.
    var expiresAt: Date?
}

nonisolated struct KeychainTokenStore: Sendable {
    private let service: String
    private let accessGroup: String?

    /// `accessGroup`: a Keychain access group, only when an extension must read the tokens.
    init(service: String = (Bundle.main.bundleIdentifier ?? "app") + ".auth", accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    func load() throws -> AuthTokens? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data else { throw RepositoryError.storage }
            return try? JSONDecoder().decode(AuthTokens.self, from: data)
        case errSecItemNotFound:
            return nil
        default:
            throw RepositoryError.storage
        }
    }

    func save(_ tokens: AuthTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let item = baseQuery.merging(attributes) { _, new in new }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw RepositoryError.storage }
        } else if status != errSecSuccess {
            throw RepositoryError.storage
        }
    }

    func clear() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw RepositoryError.storage }
    }

    private var baseQuery: [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "tokens",
        ]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        return query
    }
}
```
- `AfterFirstUnlockThisDeviceOnly`: readable by background refresh, never restored to another
  device from a backup. Stricter (`WhenUnlocked…`, biometrics with `SecAccessControl`) only
  when the plan says.
- Never `UserDefaults`, files, Core Data or logs for tokens, passwords or PINs.

## The session: one refresh at a time (`Core/Auth/AuthSession.swift`)
```swift
import Foundation

nonisolated enum AuthEvent: Sendable {
    case signedIn
    /// Refresh failed — the app shows sign-in.
    case expired
    case signedOut
}

nonisolated struct RefreshRequestDTO: Encodable, Sendable {
    let refreshToken: String
    nonisolated enum CodingKeys: String, CodingKey { case refreshToken = "refresh_token" }
}

nonisolated struct TokensDTO: Decodable, Sendable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Double?

    nonisolated enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
    }

    func toTokens(now: Date = Date()) -> AuthTokens {
        AuthTokens(accessToken: accessToken, refreshToken: refreshToken,
                   expiresAt: expiresIn.map { now.addingTimeInterval($0) })
    }
}

nonisolated enum AuthAPI {
    // API-PENDING: refresh path and body
    static func refresh(token: String) throws -> Endpoint<TokensDTO> {
        try .json(.post, "v1/auth/refresh", body: RefreshRequestDTO(refreshToken: token), requiresAuth: false)
    }
}

actor AuthSession: AuthTokenProvider {
    nonisolated let events: AsyncStream<AuthEvent>
    private let continuation: AsyncStream<AuthEvent>.Continuation
    private let store: KeychainTokenStore
    /// A client **without** auth, so refreshing never triggers another refresh.
    private let client: any APIClient
    private var refreshTask: Task<String, Error>?

    init(store: KeychainTokenStore, client: any APIClient) {
        (events, continuation) = AsyncStream.makeStream(of: AuthEvent.self)
        self.store = store
        self.client = client
    }

    func signIn(with tokens: AuthTokens) throws {
        try store.save(tokens)
        continuation.yield(.signedIn)
    }

    func signOut() throws {
        refreshTask?.cancel()
        refreshTask = nil
        try store.clear()
        continuation.yield(.signedOut)
    }

    func accessToken() async throws -> String? {
        guard let tokens = try store.load() else { return nil }
        if let expiresAt = tokens.expiresAt, expiresAt.timeIntervalSinceNow < 60 {
            return try await refreshAccessToken()
        }
        return tokens.accessToken
    }

    func refreshAccessToken() async throws -> String {
        if let refreshTask { return try await refreshTask.value }
        let task = Task { try await performRefresh() }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    private func performRefresh() async throws -> String {
        guard let tokens = try store.load() else { throw RepositoryError.unauthorized }
        do {
            let fresh = try await client.send(AuthAPI.refresh(token: tokens.refreshToken)).toTokens()
            try store.save(fresh)
            return fresh.accessToken
        } catch let error as RepositoryError {
            switch error {
            case .unauthorized, .forbidden, .rejected:
                // The refresh token is dead: sign out. Offline or 5xx keeps the session.
                try? store.clear()
                continuation.yield(.expired)
                throw RepositoryError.unauthorized
            default:
                throw error
            }
        } catch {
            throw try RepositoryError.map(error)
        }
    }
}

```
- Every request that gets a 401 at the same time awaits the **same** `refreshTask`; only one
  refresh call goes out.
- A failed refresh because of no connection does **not** sign the user out.
- The app listens to `events` (`.expired` → sign-in screen) — a Handoff to swiftui-developer.

## Wiring (`App/AppDependencies.swift`, owned by swiftui-developer)
```swift
import Foundation

nonisolated enum AuthWiring {
    static func makeClient(configuration: APIConfiguration) -> (client: HTTPAPIClient, session: AuthSession) {
        let refreshClient = HTTPAPIClient(configuration: configuration)
        let session = AuthSession(store: KeychainTokenStore(), client: refreshClient)
        return (HTTPAPIClient(configuration: configuration, auth: session), session)
    }
}
```
This shows what `AppDependencies.live` does; put the real lines there (Handoff), not a
separate `AuthWiring` type.

## Don't
- Don't log tokens, the `Authorization` header, request bodies of auth calls, or passwords.
- Don't put a token in a URL query string.
- Don't keep the access token in a `static` or global variable — always ask the session.
- Biometric unlock, PIN screens, certificate pinning, jailbreak checks: only when the plan
  (and `ios-security-auditor`) ask for them.
