#if DEBUG && os(iOS) && targetEnvironment(simulator)
import UIKit

/// In-memory fixture for consumer apps. Never reads or writes a real session.
@MainActor
private final class SimulatorSession: IdentitySession {
    private let denyRead: Bool
    private(set) var hasLocalSession = false

    init(denyRead: Bool) { self.denyRead = denyRead }

    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws {
        hasLocalSession = true
    }

    func read() async throws -> Data {
        guard hasLocalSession else { throw SessionError.signedOut }
        if denyRead { throw SessionError.http(403) }
        return Data()
    }

    func presentation(_ mapping: ProfileClaims) throws -> USPVerifiedIdentity {
        try USPVerifiedIdentity(name: "Conta simulada", number: "00000000", affiliations: 2)
    }

    func resume(_ url: URL) -> Bool { false }
    func logoutLocally() throws { hasLocalSession = false }

    func revokeAndLogout() async throws {
        throw RevocationError.endpointUnavailable
    }

    func logoutIncludingSSO(from presenter: UIViewController, postLogoutRedirect: URL) async throws -> SSOLogoutResult {
        throw RevocationError.endpointUnavailable
    }
}

extension USPAuthClient {
    /// For isolated simulator UI tests only. Remote logout and browser callbacks are unavailable.
    @objc(simulatedClientDenyingRead:)
    public static func simulated(denyingRead: Bool) -> USPAuthClient {
        USPAuthClient(session: SimulatorSession(denyRead: denyingRead), scopes: [], mapping: ProfileClaims())
    }
}
#endif
