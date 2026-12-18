#if os(iOS)
import AppAuth
import UIKit

@MainActor
final class AppCredentials: Credentials {
    let state: OIDAuthState
    let store: SessionStore
    var current: String? { state.lastTokenResponse?.accessToken }

    var expiration: Date? { state.lastTokenResponse?.accessTokenExpirationDate }

    func revoke() async throws {
        let discovery = state.lastAuthorizationResponse.request.configuration.discoveryDocument
        let endpoint = discovery?.discoveryDictionary["revocation_endpoint"] as? String
        let revocation = Revocation(issuer: store.scope.issuer, client: store.scope.client, endpoint: endpoint)
        try await revocation.send(token: state.refreshToken ?? "")
    }

    private var savedResponse: OIDTokenResponse?

    init(_ state: OIDAuthState, store: SessionStore, restored: Bool = false) {
        self.state = state
        self.store = store
        if restored { savedResponse = state.lastTokenResponse }
    }

    func fresh(force: Bool) async throws -> String {
        if force { state.setNeedsTokenRefresh() }
        return try await withCheckedThrowingContinuation { continuation in
            state.performAction { access, _, error in
                if let error = error as NSError? {
                    let invalid = error.domain == OIDOAuthTokenErrorDomain &&
                        error.code == OIDErrorCodeOAuthToken.invalidGrant.rawValue
                    continuation.resume(throwing: invalid ? SessionError.invalidGrant : .unavailable)
                } else if let access, !access.isEmpty {
                    continuation.resume(returning: access)
                } else {
                    continuation.resume(throwing: SessionError.unavailable)
                }
            }
        }
    }

    func save() throws {
        if let savedResponse, savedResponse === state.lastTokenResponse { return }
        try store.save(state)
        savedResponse = state.lastTokenResponse
    }

    func clear() throws { try store.storage.clear() }
}

/// One instance per pilot app. The API URL is fixed by trusted app configuration.
@MainActor
public final class Pilot {
    private let issuer: URL
    private let client: String
    private let redirect: URL
    private let api: URL
    private let store: SessionStore
    private var session: Session?
    private var flow: OIDExternalUserAgentSession?
    private var attempt: UUID?

    public init(issuer: URL, client: String, redirect: URL, api: URL) throws {
        for url in [issuer, api] {
            guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  parts.scheme == "https", parts.host?.isEmpty == false,
                  parts.user == nil, parts.password == nil, parts.fragment == nil else {
                throw SessionError.invalidConfiguration
            }
        }
        guard issuer.query == nil, !client.isEmpty, redirect.scheme != nil,
            redirect.scheme != "http", redirect.fragment == nil else {
            throw SessionError.invalidConfiguration
        }
        self.issuer = issuer
        self.client = client
        self.redirect = redirect
        self.api = api
        let scope = SessionScope(issuer: issuer, client: client, redirect: redirect, api: api)
        store = try SessionStore(scope: scope, storage: Vault(account: scope.account))
        if let state = try store.restore() {
            session = Session(AppCredentials(state, store: store, restored: true))
        }
    }

    /// Indicates local state only. Access may still require a refresh.
    public var hasLocalSession: Bool { session?.active == true }

    static func request(config: OIDServiceConfiguration, client: String, redirect: URL) -> OIDAuthorizationRequest {
        OIDAuthorizationRequest(configuration: config, clientId: client,
            clientSecret: nil, scopes: [OIDScopeOpenID, OIDScopeProfile], redirectURL: redirect,
            responseType: OIDResponseTypeCode, additionalParameters: nil)
    }

    public func login(from presenter: UIViewController) async throws {
        guard attempt == nil, session == nil else { throw SessionError.invalidConfiguration }
        let id = UUID()
        attempt = id
        defer { if attempt == id { attempt = nil; flow = nil } }
        let config: OIDServiceConfiguration = try await withCheckedThrowingContinuation { result in
            OIDAuthorizationService.discoverConfiguration(forIssuer: issuer) { config, _ in
                if let config { result.resume(returning: config) }
                else { result.resume(throwing: SessionError.unavailable) }
            }
        }
        guard attempt == id else { throw SessionError.signedOut }
        guard config.issuer == issuer, config.authorizationEndpoint.scheme == "https",
              config.tokenEndpoint.scheme == "https" else { throw SessionError.invalidConfiguration }
        let request = Self.request(config: config, client: client, redirect: redirect)
        let state: OIDAuthState = try await withCheckedThrowingContinuation { result in
            flow = OIDAuthState.authState(byPresenting: request, presenting: presenter) { state, _ in
                if let state { result.resume(returning: state) }
                else { result.resume(throwing: SessionError.unavailable) }
            }
        }
        guard attempt == id else { throw SessionError.signedOut }
        guard state.isAuthorized, state.lastTokenResponse?.idToken != nil,
              state.refreshToken != nil else { throw SessionError.unavailable }
        let credentials = AppCredentials(state, store: store)
        try credentials.save()
        session = Session(credentials)
    }

    public func resume(_ url: URL) -> Bool {
        guard let flow else { return false }
        do {
            try flow.resumeExternalUserAgentFlow(url)
            return true
        } catch { return false }
    }

    public func read() async throws -> Data {
        guard let session else { throw SessionError.signedOut }
        defer { if !session.active && self.session === session { self.session = nil } }
        return try await session.read { token in
            var request = URLRequest(url: self.api)
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            let transport = URLSession(configuration: .ephemeral)
            defer { transport.finishTasksAndInvalidate() }
            let (data, response) = try await transport.data(for: request, delegate: NoRedirect())
            guard let http = response as? HTTPURLResponse else { throw SessionError.unavailable }
            return (data, http.statusCode)
        }
    }

    /// Ends local access even if the server cannot confirm refresh token revocation.
    /// This does not end the browser SSO session.
    public func revokeAndLogout() async throws {
        guard let current = session, current.active else { throw RevocationError.noSession }
        session = nil
        try await current.revokeAndLogout()
    }

    public func logoutLocally() throws {
        attempt = nil
        flow?.cancel()
        flow = nil
        defer { session = nil }
        if let session { try session.logout() } else { try store.storage.clear() }
    }
}
#endif
