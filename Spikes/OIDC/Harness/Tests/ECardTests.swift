import XCTest
import UIKit
import USPOIDCKit
@testable import Host

@MainActor private final class WalletDouble: ECardSession {
    var hasLocalSession = false
    var logins = 0
    var reads = 0
    var denied = false
    var number: String? = "0042"
    var onRead: (() -> Void)?
    var failCleanup = false

    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws {
        logins += 1
        hasLocalSession = true
    }

    func read() async throws -> Data {
        reads += 1
        onRead?()
        if denied { throw SessionError.http(403) }
        return Data()
    }

    func presentation(_ mapping: ProfileClaims) throws -> ECardOIDCIdentity {
        try ECardOIDCIdentity(name: "Exemplo", number: number, affiliations: 2)
    }

    func resume(_ url: URL) -> Bool { url == PilotSettings.loginURL }
    func logoutLocally() throws {
        if failCleanup { throw SessionError.storage }
        hasLocalSession = false
    }
}

@MainActor
final class ECardTests: XCTestCase {
    private let client = WalletDouble()
    private lazy var bridge = ECardOIDCBridge(session: client, scopes: [], mapping: ProfileClaims())

    private func ensure() async -> ECardOIDCIdentity? {
        await withCheckedContinuation { result in
            bridge.ensureIdentity(from: UIViewController()) { identity, error in
                XCTAssertNotEqual(identity == nil, error == nil)
                result.resume(returning: identity)
            }
        }
    }

    func testEntryPointAndRestorationWithoutLegacyCredential() async {
        let first = await ensure()
        XCTAssertEqual(first?.numeroUSP, "0042")
        XCTAssertEqual(first?.quantidadeVinculos, 2)
        XCTAssertFalse(first?.responds(to: NSSelectorFromString("wsuserid")) ?? true)
        let second = await ensure()
        XCTAssertEqual(second?.nomeUsuario, "Exemplo")
        XCTAssertEqual(client.logins, 1)
        XCTAssertEqual(client.reads, 2)
        XCTAssertTrue(bridge.resume(PilotSettings.loginURL))
        XCTAssertEqual(PilotSettings.loginURL.scheme, "br.usp.tests.ecardoidc")
    }

    func testMissingNumberOrDeniedReadCannotReturnIdentity() async {
        client.number = nil
        let missing = await ensure()
        XCTAssertNil(missing)
        client.number = "0042"
        client.denied = true
        let denied = await ensure()
        XCTAssertNil(denied)
    }

    func testLateReadCannotReopenWallet() async {
        client.onRead = { [weak self] in try? self?.bridge.logoutLocally() }
        let value = await ensure()
        XCTAssertNil(value)
        XCTAssertFalse(client.hasLocalSession)
    }

    func testCleanupFailureBlocksStoredSession() async throws {
        client.hasLocalSession = true
        client.failCleanup = true
        XCTAssertThrowsError(try bridge.logoutLocally())
        let value = await ensure()
        XCTAssertNil(value)
        XCTAssertEqual(client.reads, 0)
        client.failCleanup = false
        try bridge.logoutLocally()
        XCTAssertFalse(client.hasLocalSession)
    }
}
