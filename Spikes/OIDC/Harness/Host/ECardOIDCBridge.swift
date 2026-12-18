import UIKit
import USPOIDCKit

/// Presentation only. This is neither a wallet Profile nor a credential.
@objc(ECardOIDCIdentity)
final class ECardOIDCIdentity: NSObject {
    @objc let nomeUsuario: String
    @objc let numeroUSP: String
    @objc let quantidadeVinculos: Int

    init(name: String, number: String?, affiliations: Int) throws {
        guard let number, !number.isEmpty else { throw IdentityError.invalidNumber }
        nomeUsuario = name
        numeroUSP = number
        quantidadeVinculos = affiliations
    }
}

@MainActor
protocol ECardSession: AnyObject {
    var hasLocalSession: Bool { get }
    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws
    func read() async throws -> Data
    func presentation(_ mapping: ProfileClaims) throws -> ECardOIDCIdentity
    func resume(_ url: URL) -> Bool
    func logoutLocally() throws
}

extension Pilot: ECardSession {
    func presentation(_ mapping: ProfileClaims) throws -> ECardOIDCIdentity {
        let profile = try identity(mapping: mapping)
        return try ECardOIDCIdentity(name: profile.user.nomeUsuario, number: profile.numeroUSP,
                                     affiliations: profile.user.vinculos.count)
    }
}

@MainActor
@objc(ECardOIDCBridge)
final class ECardOIDCBridge: NSObject {
    private let session: ECardSession
    private let scopes: [String]
    private let mapping: ProfileClaims
    private var generation = 0
    private var verifying = false
    private var cleanupFailed = false

    init(session: ECardSession, scopes: [String], mapping: ProfileClaims) {
        self.session = session
        self.scopes = scopes
        self.mapping = mapping
    }

    @objc(initWithIssuer:client:redirect:protectedGET:scopes:numberClaim:affiliationsClaim:error:)
    convenience init(issuer: URL, client: String, redirect: URL, protectedGET: URL,
                     scopes: [String], numberClaim: String, affiliationsClaim: String) throws {
        let pilot = try Pilot(issuer: issuer, client: client, redirect: redirect, api: protectedGET)
        self.init(session: pilot, scopes: scopes,
                  mapping: ProfileClaims(number: numberClaim, affiliations: affiliationsClaim))
    }

    @objc func resume(_ url: URL) -> Bool { session.resume(url) }

    @objc(ensureIdentityFromViewController:completion:)
    func ensureIdentity(from presenter: UIViewController,
                        completion: @escaping (ECardOIDCIdentity?, NSError?) -> Void) {
        let start = generation
        Task { @MainActor in
            do {
                guard start == generation else { throw SessionError.signedOut }
                let value = try await verify(from: presenter, policy: .shared)
                guard start == generation else { throw SessionError.signedOut }
                completion(value, nil)
            } catch {
                // The app needs a terminal failure, never the provider's request or token.
                completion(nil, NSError(domain: "ECardOIDCPilot", code: 1))
            }
        }
    }

    func verify(from presenter: UIViewController, policy: LoginPolicy) async throws -> ECardOIDCIdentity {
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

    func invalidate() { generation += 1 }

    @objc func logoutLocally() throws {
        invalidate()
        cleanupFailed = true
        try session.logoutLocally()
        cleanupFailed = false
    }
}
