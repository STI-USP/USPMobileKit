#if os(iOS)
import AppAuth
import XCTest
@testable import USPOIDCKit

private final class Memory: SessionStorage {
    var data: Data?
    var locked = false
    var failWrite = false
    func load() throws -> Data? {
        if locked { throw SessionError.storage }
        return data
    }
    func write(_ data: Data) throws {
        if failWrite { throw SessionError.storage }
        self.data = data
    }
    func clear() { data = nil }
}

final class StoreTests: XCTestCase {
    private let memory = Memory()
    private let scope = SessionScope(issuer: URL(string: "https://issuer.invalid")!,
        client: "test", redirect: URL(string: "test.app:/callback")!,
        api: URL(string: "https://api.invalid/read")!)
    private var store: SessionStore { SessionStore(scope: scope, storage: memory) }

    @MainActor private func state(client: String = "test", refresh: String = "first", subject: String? = nil,
                                  endpoint: URL? = nil) throws -> OIDAuthState {
        let config = OIDServiceConfiguration(authorizationEndpoint: scope.issuer.appendingPathComponent("authorize"),
            tokenEndpoint: endpoint ?? scope.issuer.appendingPathComponent("token"), issuer: scope.issuer)
        let request = Pilot.request(config: config, client: client, redirect: scope.redirect)
        let response = OIDAuthorizationResponse(request: request, parameters: ["code": "synthetic" as NSString])
        let exchange = try XCTUnwrap(response.tokenExchangeRequest())
        var parameters: [String: NSObject & NSCopying] = [
            "access_token": "synthetic" as NSString, "refresh_token": refresh as NSString,
            "token_type": "Bearer" as NSString, "expires_in": NSNumber(value: 3600)]
        if let subject {
            func section(_ values: [String: Any]) throws -> String {
                try JSONSerialization.data(withJSONObject: values).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: "=", with: "")
            }
            let header = try section(["alg": "RS256"])
            let payload = try section(["iss": scope.issuer.absoluteString, "sub": subject, "aud": client,
                                       "iat": 10, "exp": 20, "numeroUSP": "0007", "name": "Exemplo"])
            // Parser fixture only, never sent to an issuer or used for API authorization.
            parameters["id_token"] = "\(header).\(payload).synthetic" as NSString
        }
        let token = OIDTokenResponse(request: exchange, parameters: parameters)
        return OIDAuthState(authorizationResponse: response, tokenResponse: token)
    }

    @MainActor func testRestorationRejectsIncompatibleTokenEndpoint() async throws {
        let endpoint = try XCTUnwrap(URL(string: "https://issuer.invalid/token#fragment"))
        let invalid = try state(endpoint: endpoint)
        memory.data = try NSKeyedArchiver.archivedData(withRootObject: invalid, requiringSecureCoding: true)
        XCTAssertNil(try store.restoreSession())
        XCTAssertNil(memory.data)
    }

    @MainActor func testIdentityAfterRestoreAndSubjectChangeAfterMissingIDToken() async throws {
        let initial = try state(subject: "A")
        let credentials = AppCredentials(initial, store: store)
        try credentials.save()
        let identity = try credentials.identity(mapping: ProfileClaims())
        XCTAssertEqual(identity.subject, "A")
        XCTAssertEqual(identity.numeroUSP, "0007")
        XCTAssertEqual(identity.user.nomeUsuario, "Exemplo")
        XCTAssertEqual(identity.user.wsuserid, "")

        let restored = try XCTUnwrap(store.restoreSession())
        let next = AppCredentials(restored.state, store: store, restored: true, subject: restored.subject)
        XCTAssertEqual(try next.identity(mapping: ProfileClaims()).subject, "A")
        restored.state.update(with: try state(refresh: "second").lastTokenResponse, error: nil)
        try next.save()
        XCTAssertThrowsError(try next.identity(mapping: ProfileClaims())) {
            XCTAssertEqual($0 as? IdentityError, .missingIDToken)
        }
        let rotated = try XCTUnwrap(store.restoreSession())
        XCTAssertEqual(rotated.subject, "A")
        let last = AppCredentials(rotated.state, store: store, restored: true, subject: rotated.subject)
        rotated.state.update(with: try state(subject: "B").lastTokenResponse, error: nil)
        let session = Session(last)
        do {
            _ = try await session.read { _ in XCTFail(); return (Data(), 200) }
            XCTFail()
        } catch { XCTAssertEqual(error as? IdentityError, .invalidIdentity) }
        XCTAssertFalse(session.active)
        XCTAssertNil(memory.data)
    }

    @MainActor func testCustomScopesAreOptIn() async throws {
        let config = try state().lastAuthorizationResponse.request.configuration
        let request = Pilot.request(config: config, client: scope.client, redirect: scope.redirect,
                                    additionalScopes: ["email", "custom-profile"])
        XCTAssertEqual(Set((request.scope ?? "").split(separator: " ")),
                       ["openid", "profile", "email", "custom-profile"])
    }

    @MainActor func testRestoredAppAuthExpiryAndMissingRevocationEndpoint() async throws {
        try store.save(state())
        let restored = try XCTUnwrap(store.restore())
        let credentials = AppCredentials(restored, store: store, restored: true)
        XCTAssertGreaterThan(try XCTUnwrap(credentials.expiration), Date())
        let session = Session(credentials)
        let result = try await session.read { _ in (Data([1]), 200) }
        XCTAssertEqual(result, Data([1]))
        do {
            try await session.revokeAndLogout()
            XCTFail()
        } catch { XCTAssertEqual(error as? RevocationError, .endpointUnavailable) }
        XCTAssertNil(memory.data)
        XCTAssertFalse(session.active)
    }

    @MainActor func testMigrationAndRotation() async throws {
        let old = try NSKeyedArchiver.archivedData(withRootObject: state(), requiringSecureCoding: true)
        memory.data = old
        memory.failWrite = true
        XCTAssertThrowsError(try store.restore())
        XCTAssertTrue(memory.data == old)
        memory.failWrite = false
        XCTAssertEqual(try store.restore()?.refreshToken, "first")
        XCTAssertFalse(memory.data == old)
        try store.save(state(refresh: "second"))
        XCTAssertEqual(try store.restore()?.refreshToken, "second")
        memory.clear()
        XCTAssertNil(try store.restore())
    }

    @MainActor func testRejectsForeignClientAndAPI() async throws {
        memory.data = try NSKeyedArchiver.archivedData(withRootObject: state(client: "other"), requiringSecureCoding: true)
        XCTAssertNil(try store.restore())
        XCTAssertNil(memory.data)
        try store.save(state())
        let other = SessionScope(issuer: scope.issuer, client: scope.client,
            redirect: scope.redirect, api: scope.api.appendingPathComponent("other"))
        XCTAssertNotEqual(try scope.account, try other.account)
        XCTAssertNil(try SessionStore(scope: other, storage: memory).restore())
    }

    func testFutureVersionAndLockedStorageArePreserved() throws {
        let future = Data(#"{"version":3}"#.utf8)
        memory.data = future
        memory.locked = true
        XCTAssertThrowsError(try store.restore()) { XCTAssertTrue($0 is SessionError) }
        memory.locked = false
        XCTAssertThrowsError(try store.restore()) { XCTAssertTrue($0 is SessionStoreError) }
        XCTAssertEqual(memory.data, future)
    }

    func testCorruptionAllowsNewLogin() throws {
        memory.data = Data([0, 1])
        XCTAssertNil(try store.restore())
        XCTAssertNil(memory.data)
    }
}
#endif
