#if os(iOS)
import UIKit

/// Presentation only. This is neither a wallet Profile nor a credential.
@objc(USPVerifiedIdentity)
public final class USPVerifiedIdentity: NSObject {
    @objc public let nomeUsuario: String
    @objc public let numeroUSP: String
    @objc public let quantidadeVinculos: Int

    init(name: String, number: String?, affiliations: Int) throws {
        guard let number, !number.isEmpty else { throw IdentityError.invalidNumber }
        nomeUsuario = name
        numeroUSP = number
        quantidadeVinculos = affiliations
    }
}

@MainActor
protocol IdentitySession: AnyObject {
    var hasLocalSession: Bool { get }
    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws
    func read() async throws -> Data
    func presentation(_ mapping: ProfileClaims) throws -> USPVerifiedIdentity
    func resume(_ url: URL) -> Bool
    func logoutLocally() throws
    func revokeAndLogout() async throws
    func logoutIncludingSSO(from presenter: UIViewController, postLogoutRedirect: URL) async throws -> SSOLogoutResult
}

extension Pilot: IdentitySession {
    func presentation(_ mapping: ProfileClaims) throws -> USPVerifiedIdentity {
        let profile = try identity(mapping: mapping)
        return try USPVerifiedIdentity(name: profile.user.nomeUsuario, number: profile.numeroUSP,
                                     affiliations: profile.user.vinculos.count)
    }
}

/// Retain one client per configuration. Route callbacks to this same instance.
/// Verification requires a successful protected GET and an explicit USP number.
@MainActor
@objc(USPAuthClient)
public final class USPAuthClient: NSObject {
    private let session: IdentitySession
    private let scopes: [String]
    private let mapping: ProfileClaims
    private var generation = 0
    private var verifying = false
    private var cleanupFailed = false

    init(session: IdentitySession, scopes: [String], mapping: ProfileClaims) {
        self.session = session
        self.scopes = scopes
        self.mapping = mapping
    }

    @objc(initWithIssuer:client:redirect:protectedGET:scopes:numberClaim:affiliationsClaim:error:)
    public convenience init(issuer: URL, client: String, redirect: URL, protectedGET: URL,
                     scopes: [String], numberClaim: String, affiliationsClaim: String) throws {
        guard !numberClaim.isEmpty, !affiliationsClaim.isEmpty, numberClaim != affiliationsClaim else {
            throw SessionError.invalidConfiguration
        }
        let pilot = try Pilot(issuer: issuer, client: client, redirect: redirect, api: protectedGET)
        self.init(session: pilot, scopes: scopes,
                  mapping: ProfileClaims(number: numberClaim, affiliations: affiliationsClaim))
    }

    /// Local state alone does not authorize access.
    @objc public var hasLocalSession: Bool { !cleanupFailed && session.hasLocalSession }

    @objc public func resume(_ url: URL) -> Bool { session.resume(url) }

    @objc(ensureIdentityFromViewController:completion:)
    public func ensureIdentity(from presenter: UIViewController,
                        completion: @escaping (USPVerifiedIdentity?, NSError?) -> Void) {
        let start = generation
        Task { @MainActor in
            do {
                guard start == generation else { throw SessionError.signedOut }
                let value = try await verify(from: presenter, policy: .shared)
                guard start == generation else { throw SessionError.signedOut }
                completion(value, nil)
            } catch {
                // The app needs a terminal failure, never the provider's request or token.
                completion(nil, NSError(domain: "USPAuthClient", code: 1))
            }
        }
    }

    public func verify(from presenter: UIViewController, policy: LoginPolicy = .shared) async throws -> USPVerifiedIdentity {
        guard !verifying, !cleanupFailed else { throw SessionError.unavailable }
        verifying = true
        defer { verifying = false }
        let start = generation
        if !session.hasLocalSession {
            try await session.login(from: presenter, policy: policy, additionalScopes: scopes)
        } else if policy == .reauthenticate {
            throw SessionError.invalidRequest
        }
        guard start == generation, session.hasLocalSession else { throw SessionError.signedOut }
        _ = try await session.read()
        guard start == generation, session.hasLocalSession else { throw SessionError.signedOut }
        return try session.presentation(mapping)
    }

    public func revokeAndLogout() async throws {
        generation += 1
        do {
            try await session.revokeAndLogout()
        } catch RevocationError.localCleanupFailed {
            cleanupFailed = true
            throw RevocationError.localCleanupFailed
        }
    }

    @objc(revokeAndLogoutWithCompletion:)
    public func revokeAndLogout(completion: @escaping (NSError?) -> Void) {
        // Invalidate queued verification before dispatching the asynchronous exit.
        generation += 1
        let start = generation
        Task { @MainActor in
            do {
                guard start == generation else { throw SessionError.signedOut }
                try await revokeAndLogout()
                completion(nil)
            } catch {
                completion(NSError(domain: "USPAuthClient", code: 2))
            }
        }
    }

    /// Shared browser logout must be explicitly requested by the user.
    public func logoutIncludingSSO(from presenter: UIViewController,
                                   postLogoutRedirect: URL) async throws -> SSOLogoutResult {
        generation += 1
        let result = try await session.logoutIncludingSSO(from: presenter, postLogoutRedirect: postLogoutRedirect)
        if result.application == .revocationFailed(.localCleanupFailed) { cleanupFailed = true }
        return result
    }

    /// Reports app revocation and browser return separately. Return does not prove global logout.
    @objc(logoutIncludingSSOFromViewController:postLogoutRedirect:completion:)
    public func logoutIncludingSSO(from presenter: UIViewController, postLogoutRedirect: URL,
                                   completion: @escaping (Bool, Bool, NSError?) -> Void) {
        // Invalidate queued verification before dispatching the asynchronous exit.
        generation += 1
        let start = generation
        Task { @MainActor in
            do {
                guard start == generation else { throw SessionError.signedOut }
                let result = try await logoutIncludingSSO(from: presenter, postLogoutRedirect: postLogoutRedirect)
                completion(result.application == .completed, result.browser == .returned, nil)
            } catch {
                completion(false, false, NSError(domain: "USPAuthClient", code: 2))
            }
        }
    }

    @objc public func logoutLocally() throws {
        generation += 1
        cleanupFailed = true
        try session.logoutLocally()
        cleanupFailed = false
    }
}
#endif
