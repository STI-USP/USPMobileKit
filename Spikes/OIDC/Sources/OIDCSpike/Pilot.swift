#if os(iOS)
import AppAuth
import UIKit

@MainActor
private final class AppCredentials: Credentials {
    let state: OIDAuthState
    let vault: Vault
    var current: String? { state.lastTokenResponse?.accessToken }

    init(_ state: OIDAuthState, vault: Vault) {
        self.state = state
        self.vault = vault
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
        try vault.write(NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: true))
    }

    func clear() throws { try vault.clear() }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One instance per pilot app. The API URL is fixed by trusted app configuration.
@MainActor
public final class Pilot {
    private let issuer: URL
    private let client: String
    private let redirect: URL
    private let api: URL
    private let vault: Vault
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
        vault = Vault(account: try JSONEncoder().encode([issuer.absoluteString, client,
            redirect.absoluteString, api.absoluteString]).base64EncodedString())
        if let data = try vault.load() {
            guard let state = try NSKeyedUnarchiver.unarchivedObject(ofClass: OIDAuthState.self, from: data),
                  state.isAuthorized else { throw SessionError.storage }
            session = Session(AppCredentials(state, vault: vault))
        }
    }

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
        let credentials = AppCredentials(state, vault: vault)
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

    public func logoutLocally() throws {
        attempt = nil
        flow?.cancel()
        flow = nil
        defer { session = nil }
        if let session { try session.logout() } else { try vault.clear() }
    }
}
#endif
