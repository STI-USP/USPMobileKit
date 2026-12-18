import XCTest
import UIKit
@testable import USPOIDCKit
@testable import Host

@MainActor private final class WalletDouble: IdentitySession {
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

    func presentation(_ mapping: ProfileClaims) throws -> USPVerifiedIdentity {
        try USPVerifiedIdentity(name: "Exemplo", number: number, affiliations: 2)
    }

    func resume(_ url: URL) -> Bool { url == PilotSettings.loginURL }
    func revokeAndLogout() async throws {
        if failCleanup { throw RevocationError.localCleanupFailed }
        try logoutLocally()
    }
    func logoutIncludingSSO(from presenter: UIViewController, postLogoutRedirect: URL) async throws -> SSOLogoutResult {
        try logoutLocally()
        return SSOLogoutResult(application: .completed, browser: .cancelled)
    }
    func logoutLocally() throws {
        if failCleanup { throw SessionError.storage }
        hasLocalSession = false
    }
}

@MainActor
final class ECardTests: XCTestCase {
    private let client = WalletDouble()
    private lazy var bridge = USPAuthClient(session: client, scopes: [], mapping: ProfileClaims())

    private func ensure() async -> USPVerifiedIdentity? {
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

    func testSharedExitSeparatesBrowserCancellationFromAppRevocation() async {
        client.hasLocalSession = true
        await withCheckedContinuation { done in
            bridge.logoutIncludingSSO(from: UIViewController(), postLogoutRedirect: PilotSettings.logoutURL) {
                completed, returned, error in
                XCTAssertTrue(completed)
                XCTAssertFalse(returned)
                XCTAssertNil(error)
                done.resume()
            }
        }
        XCTAssertFalse(bridge.hasLocalSession)
    }

    func testRevocationErrorIsSanitized() async {
        client.hasLocalSession = true
        client.failCleanup = true
        await withCheckedContinuation { done in
            bridge.revokeAndLogout { error in
                XCTAssertEqual(error?.domain, "USPAuthClient")
                XCTAssertEqual(error?.code, 2)
                XCTAssertTrue(error?.userInfo.isEmpty == true)
                done.resume()
            }
        }
        XCTAssertFalse(bridge.hasLocalSession)
        let blocked = await ensure()
        XCTAssertNil(blocked)
    }

    func testQueuedVerificationIsInvalidatedImmediatelyByRevocation() async {
        client.hasLocalSession = true
        let verified = expectation(description: "Verification rejected")
        let revoked = expectation(description: "Revoked")
        bridge.ensureIdentity(from: UIViewController()) { identity, error in
            XCTAssertNil(identity)
            XCTAssertEqual(error?.code, 1)
            verified.fulfill()
        }
        bridge.revokeAndLogout { error in
            XCTAssertNil(error)
            revoked.fulfill()
        }
        await fulfillment(of: [verified, revoked], timeout: 2)
        XCTAssertEqual(client.reads, 0)
    }

    func testOIDCDenialAndLogoutKeepSelectedClient() async throws {
        let selection = try XCTUnwrap(USPAuthSelection(mode: "oidc", makeOAuth1: {
            XCTFail("Unexpected OAuth1 fallback")
            return nil
        }, makeOIDC: { self.bridge }))
        XCTAssertTrue(selection.resume(PilotSettings.loginURL))
        XCTAssertFalse(selection.resume(PilotSettings.logoutURL))
        client.denied = true
        let selected = try XCTUnwrap(selection.oidc)
        do {
            _ = try await selected.verify(from: UIViewController())
            XCTFail("Expected denial")
        } catch {
            XCTAssertEqual(error as? SessionError, .http(403))
        }
        try selected.logoutLocally()
        XCTAssertTrue(selection.oidc === bridge)
        XCTAssertNil(selection.oauth1)
        XCTAssertFalse(client.hasLocalSession)
    }

    func testHostRespectsBundledModeWithoutFallback() {
        let model = PilotModel()
        let mode = Bundle.main.object(forInfoDictionaryKey: "USPAuthMode") as? String
        XCTAssertTrue(mode == "oidc" || mode == "oauth1")
        XCTAssertEqual(model.legacy, mode == "oauth1")
        if model.legacy || Bundle.main.url(forResource: "Pilot.local", withExtension: "json") == nil {
            XCTAssertFalse(model.configured)
            XCTAssertFalse(model.local)
        }
    }
}
