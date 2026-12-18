import UIKit
import USPOIDCKit
import USPAuthKit

@MainActor
protocol CardapioSession: AnyObject {
    var hasLocalSession: Bool { get }
    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws
    func checkAccess() async throws
    func snapshot(mapping: ProfileClaims) throws -> AuthenticatedUserSnapshot
    func logoutLocally() throws
}

extension Pilot: CardapioSession {
    func checkAccess() async throws {
        // The configured base URL must be a protected read-only probe.
        _ = try await read()
    }

    func snapshot(mapping: ProfileClaims) throws -> AuthenticatedUserSnapshot {
        let identity = try identity(mapping: mapping)
        return AuthenticatedUserSnapshot(profile: identity.user, number: identity.numeroUSP)
    }
}

extension AuthenticatedUserSnapshot {
    init(profile user: USPAuthUser, number: String?) {
        let links: [[String: Any]] = user.vinculos.map {
            ["nomeVinculo": $0.nomeVinculo, "tipoVinculo": $0.tipoVinculo,
             "nomeUnidade": $0.nomeUnidade, "siglaUnidade": $0.siglaUnidade,
             "codigoUnidade": $0.codigoUnidade, "codigoSetor": $0.codigoSetor]
        }
        var data: [String: Any] = ["vinculo": links]
        data["numeroUSP"] = number
        self.init(name: user.nomeUsuario, login: user.loginUsuario, identifier: nil, data: data)
    }
}

@MainActor
final class CardapioOIDCProvider: AuthenticationProviding {
    private let client: CardapioSession
    private let scopes: [String]
    private let mapping: ProfileClaims
    private var verified = false
    private var generation = 0
    private var busy = false
    private(set) var cleanupFailed = false

    init(client: CardapioSession, scopes: [String], mapping: ProfileClaims) {
        self.client = client
        self.scopes = scopes
        self.mapping = mapping
    }

    var isAuthenticated: Bool { verified && client.hasLocalSession }
    var currentUser: AuthenticatedUserSnapshot? {
        guard isAuthenticated else { return nil }
        return try? client.snapshot(mapping: mapping)
    }

    func ensureLoggedIn(from viewController: UIViewController,
                        completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        let start = generation
        Task { @MainActor in
            guard start == generation else { completion(false); return }
            let success = await verify(from: viewController)
            completion(success && start == generation)
        }
    }

    func verify(from presenter: UIViewController, policy: LoginPolicy = .shared) async -> Bool {
        guard !busy, !cleanupFailed else { return false }
        busy = true
        defer { busy = false }
        let start = generation
        verified = false
        do {
            if !client.hasLocalSession {
                try await client.login(from: presenter, policy: policy, additionalScopes: scopes)
            } else if policy == .reauthenticate {
                return false
            }
            guard generation == start, client.hasLocalSession else { return false }
            try await client.checkAccess()
            guard generation == start, client.hasLocalSession else { return false }
            verified = true
            return true
        } catch {
            return false
        }
    }

    func invalidate() {
        generation += 1
        verified = false
    }

    // AuthenticationProviding has a synchronous logout contract.
    func logout() {
        invalidate()
        do {
            try client.logoutLocally()
            cleanupFailed = false
        } catch {
            cleanupFailed = true
        }
    }
}
