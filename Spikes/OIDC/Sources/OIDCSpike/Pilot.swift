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

    private var subject: String?

    init(_ state: OIDAuthState, store: SessionStore, restored: Bool = false, subject: String? = nil) {
        self.subject = subject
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
        subject = try store.save(state, expectedSubject: subject)
        savedResponse = state.lastTokenResponse
    }

    func identity(mapping: ProfileClaims) throws -> InstitutionalIdentity {
        guard let claims = try store.claims(state) else { throw IdentityError.missingIDToken }
        let identity = try InstitutionalIdentity(claims: claims, issuer: store.scope.issuer,
                                                 client: store.scope.client, mapping: mapping)
        guard identity.subject == subject else { throw IdentityError.invalidIdentity }
        return identity
    }

    func clear() throws { try store.storage.clear() }
}

/// One instance per pilot app. The API URL is fixed by trusted app configuration.
@MainActor
public final class Pilot {
    private let issuer: URL
    private let client: String
    private let redirect: URL
    private let api: AuthenticatedAPI
    private let devices: DeviceRegistry?
    private let onEnd: (@MainActor () -> Void)?
    private var signingOut = false
    private var browserLogout: BrowserLogout?
    private let store: SessionStore
    private var session: Session?
    private weak var profileSource: AppCredentials?
    private var flow: OIDExternalUserAgentSession?
    private var attempt: UUID?

    public convenience init(issuer: URL, client: String, redirect: URL, api: URL) throws {
        try self.init(issuer: issuer, client: client, redirect: redirect, api: api, devices: nil)
    }

    public init(issuer: URL, client: String, redirect: URL, api: URL, devices: DeviceConfiguration?) throws {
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
        let network = AuthenticatedAPI(base: api)
        self.api = network
        self.onEnd = devices?.onTokenRemovalRequired
        if let devices {
            guard api.query == nil, let support = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask).first else {
                throw SessionError.invalidConfiguration
            }
            self.devices = DeviceRegistry(configuration: devices, api: network,
                                          directory: support.appendingPathComponent("USP.OIDCSpike"))
        } else {
            self.devices = nil
        }
        let scope = SessionScope(issuer: issuer, client: client, redirect: redirect, api: api)
        store = try SessionStore(scope: scope, storage: Vault(account: scope.account))
        if let restored = try store.restoreSession() {
            let credentials = AppCredentials(restored.state, store: store, restored: true, subject: restored.subject)
            profileSource = credentials
            session = Session(credentials, onEnd: onEnd)
        }
    }

    /// Indicates local state only. Access may still require a refresh.
    public var hasLocalSession: Bool { session?.active == true }

    /// Snapshot for display only. This does not renew tokens or authorize an API call.
    public func identity(mapping: ProfileClaims = ProfileClaims()) throws -> InstitutionalIdentity {
        guard hasLocalSession, let profileSource else { throw SessionError.signedOut }
        return try profileSource.identity(mapping: mapping)
    }

    static func request(config: OIDServiceConfiguration, client: String, redirect: URL,
                        additionalScopes: [String] = [], policy: LoginPolicy = .shared) -> OIDAuthorizationRequest {
        OIDAuthorizationRequest(configuration: config, clientId: client,
            clientSecret: nil, scopes: [OIDScopeOpenID, OIDScopeProfile] + additionalScopes, redirectURL: redirect,
            responseType: OIDResponseTypeCode,
            additionalParameters: policy == .reauthenticate ? ["prompt": "login"] : nil)
    }

    public func login(from presenter: UIViewController) async throws {
        try await login(from: presenter, additionalScopes: [])
    }

    public func login(from presenter: UIViewController, additionalScopes: [String]) async throws {
        try await login(from: presenter, policy: .shared, additionalScopes: additionalScopes)
    }

    public func login(from presenter: UIViewController, policy: LoginPolicy,
                      additionalScopes: [String] = []) async throws {
        guard !signingOut, attempt == nil, session == nil else { throw SessionError.invalidConfiguration }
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
        let request = Self.request(config: config, client: client, redirect: redirect,
                                   additionalScopes: additionalScopes, policy: policy)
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
        profileSource = credentials
        session = Session(credentials, onEnd: onEnd)
    }

    public func resume(_ url: URL) -> Bool {
        if let browserLogout { return browserLogout.resume(url) }
        guard let flow else { return false }
        do {
            try flow.resumeExternalUserAgentFlow(url)
            return true
        } catch { return false }
    }

    public func read() async throws -> Data {
        try await send(.get).data
    }

    /// Pass unescaped path segments. Only GET can be replayed after a 401.
    public func send(_ operation: APIOperation, path: [String] = [],
                     query: [URLQueryItem] = []) async throws -> APIResponse {
        guard let session else { throw SessionError.signedOut }
        defer { if !session.active && self.session === session { self.session = nil } }
        return try await api.send(operation, path: path, query: query, session: session)
    }

    /// Call after login or restoration and whenever the host receives a new FCM token.
    public func registerDevice(fcmToken: String) async throws {
        guard let devices else { throw DeviceError.notConfigured }
        guard let session else { throw SessionError.signedOut }
        defer { if !session.active && self.session === session { self.session = nil } }
        try await devices.register(token: fcmToken, session: session)
    }

    /// With device registration enabled, attempts deactivation before revocation.
    /// This does not end the browser SSO session.
    public func revokeAndLogout() async throws {
        guard let current = session, current.active else { throw RevocationError.noSession }
        signingOut = true
        session = nil
        defer { signingOut = false }
        try await close(current)
    }

    /// Explicitly requests provider logout. May affect other apps sharing browser cookies.
    public func logoutIncludingSSO(from presenter: UIViewController,
                                   postLogoutRedirect: URL) async throws -> SSOLogoutResult {
        guard let current = session, current.active, let source = profileSource else {
            throw RevocationError.noSession
        }
        signingOut = true
        session = nil
        let browser = BrowserLogout()
        browserLogout = browser
        defer { browserLogout = nil; signingOut = false }
        return await browser.run(configuration: source.state.lastAuthorizationResponse.request.configuration,
            issuer: issuer, hint: source.state.lastTokenResponse?.idToken, redirect: postLogoutRedirect,
            applicationLogout: { try await self.close(current) },
            makeAgent: { OIDExternalUserAgentIOS(presenting: presenter, prefersEphemeralSession: false) })
    }

    private func close(_ current: Session) async throws {
        if let devices {
            try await devices.revokeAndLogout(session: current)
        } else {
            try await current.revokeAndLogout()
        }
    }

    public func logoutLocally() throws {
        browserLogout?.cancel()
        attempt = nil
        flow?.cancel()
        flow = nil
        defer { session = nil }
        if let session { try session.logout() } else { try store.storage.clear() }
    }
}
#endif
