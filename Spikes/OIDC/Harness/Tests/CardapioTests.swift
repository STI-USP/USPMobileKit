import XCTest
import UIKit
import USPOIDCKit
import USPAuthKit
@testable import Host

@MainActor
private final class ConsumerDouble: CardapioSession {
    var hasLocalSession = false
    var loginCount = 0
    var reads = 0
    var scopes: [String] = []
    var failRead = false
    var missingProfile = false
    var failCleanup = false
    var duringRead: (() -> Void)?

    func login(from presenter: UIViewController, policy: LoginPolicy, additionalScopes: [String]) async throws {
        loginCount += 1
        scopes = additionalScopes
        hasLocalSession = true
    }

    func checkAccess() async throws {
        reads += 1
        duringRead?()
        if failRead { throw SessionError.http(403) }
    }

    func snapshot(mapping: ProfileClaims) throws -> AuthenticatedUserSnapshot {
        if missingProfile { throw IdentityError.missingIDToken }
        return AuthenticatedUserSnapshot(name: "Exemplo", login: nil, identifier: nil, data: [:])
    }

    func logoutLocally() throws {
        if failCleanup { throw SessionError.storage }
        hasLocalSession = false
    }
}

@MainActor
final class CardapioTests: XCTestCase {
    private func adapter(_ client: ConsumerDouble) -> CardapioOIDCProvider {
        CardapioOIDCProvider(client: client, scopes: ["teste"], mapping: ProfileClaims())
    }

    func testProfileSnapshotExcludesLegacyIdentifiersAndUnrelatedFields() async throws {
        let profile = USPAuthUser(dictionary: [
            "nomeUsuario": "Exemplo", "loginUsuario": "teste", "wsuserid": "ignored",
            "vinculo": [["nomeVinculo": "Aluno", "siglaUnidade": "TEST"]]
        ])
        let snapshot = AuthenticatedUserSnapshot(profile: profile, number: "0042")
        let data = try XCTUnwrap(snapshot.data as? [String: Any])
        XCTAssertEqual(snapshot.name, "Exemplo")
        XCTAssertNil(snapshot.identifier)
        XCTAssertEqual(Set(data.keys), ["numeroUSP", "vinculo"])
        XCTAssertEqual(data["numeroUSP"] as? String, "0042")
        let links = try XCTUnwrap(data["vinculo"] as? [[String: Any]])
        XCTAssertEqual(links.first?["nomeVinculo"] as? String, "Aluno")
        XCTAssertEqual(links.first?["siglaUnidade"] as? String, "TEST")
    }

    func testLoginThroughConsumerContractAndLogout() async {
        let client = ConsumerDouble()
        let provider: AuthenticationProviding = adapter(client)
        let success: Bool = await withCheckedContinuation { result in
            provider.ensureLoggedIn(from: UIViewController()) { result.resume(returning: $0) }
        }
        XCTAssertTrue(success)
        XCTAssertEqual(client.loginCount, 1)
        XCTAssertEqual(client.scopes, ["teste"])
        XCTAssertEqual(client.reads, 1)
        XCTAssertEqual(provider.currentUser?.name, "Exemplo")
        provider.logout()
        XCTAssertFalse(provider.isAuthenticated)
        XCTAssertNil(provider.currentUser)
    }

    func testRestorationRequiresSuccessfulGETAndAllowsRetry() async {
        let client = ConsumerDouble()
        client.hasLocalSession = true
        client.failRead = true
        let provider = adapter(client)
        XCTAssertFalse(provider.isAuthenticated)
        let first = await provider.verify(from: UIViewController())
        XCTAssertFalse(first)
        XCTAssertNil(provider.currentUser)
        client.failRead = false
        client.missingProfile = true
        let second = await provider.verify(from: UIViewController())
        XCTAssertTrue(second)
        XCTAssertTrue(provider.isAuthenticated)
        XCTAssertNil(provider.currentUser)
        XCTAssertEqual(client.loginCount, 0)
        XCTAssertEqual(client.reads, 2)
    }

    func testLogoutDiscardsLateRead() async {
        let client = ConsumerDouble()
        let provider = adapter(client)
        client.duringRead = { [weak provider] in provider?.logout() }
        let result = await provider.verify(from: UIViewController())
        XCTAssertFalse(result)
        XCTAssertFalse(provider.isAuthenticated)
    }

    func testLogoutBeforeScheduledLoginDoesNotReopenSession() async {
        let client = ConsumerDouble()
        let provider = adapter(client)
        let result: Bool = await withCheckedContinuation { result in
            provider.ensureLoggedIn(from: UIViewController()) { result.resume(returning: $0) }
            provider.logout()
        }
        XCTAssertFalse(result)
        XCTAssertEqual(client.loginCount, 0)
    }

    func testCleanupFailureBlocksReuseUntilRetry() async {
        let client = ConsumerDouble()
        client.hasLocalSession = true
        client.failCleanup = true
        let provider = adapter(client)
        provider.logout()
        let success = await provider.verify(from: UIViewController())
        XCTAssertFalse(success)
        XCTAssertTrue(provider.cleanupFailed)
        XCTAssertEqual(client.reads, 0)
        client.failCleanup = false
        provider.logout()
        XCTAssertFalse(provider.cleanupFailed)
    }

    func testConfigRejectsPlaceholderAndUnsafeProbe() async throws {
        for url in ["http://api.example/read", "https://api.invalid/read", "https://api.example/read?q=x"] {
            let settings = PilotSettings(issuer: URL(string: "https://issuer.example")!,
                clientID: "test", protectedGET: URL(string: url)!, additionalScopes: [],
                numberClaim: "numeroUSP", affiliationsClaim: "vinculos")
            XCTAssertThrowsError(try settings.validate())
        }
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = try XCTUnwrap(types?.first?["CFBundleURLSchemes"] as? [String])
        XCTAssertTrue(schemes.contains(PilotSettings.loginURL.scheme!))
        XCTAssertTrue(schemes.contains(PilotSettings.logoutURL.scheme!))
        XCTAssertNotEqual(PilotSettings.loginURL, PilotSettings.logoutURL)
    }
}
