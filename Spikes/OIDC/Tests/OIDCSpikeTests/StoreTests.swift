#if os(iOS)
import AppAuth
import XCTest
@testable import OIDCSpike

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

    @MainActor private func state(client: String = "test", refresh: String = "first") throws -> OIDAuthState {
        let config = OIDServiceConfiguration(authorizationEndpoint: scope.issuer.appendingPathComponent("authorize"),
            tokenEndpoint: scope.issuer.appendingPathComponent("token"), issuer: scope.issuer)
        let request = Pilot.request(config: config, client: client, redirect: scope.redirect)
        let response = OIDAuthorizationResponse(request: request, parameters: ["code": "synthetic" as NSString])
        let exchange = try XCTUnwrap(response.tokenExchangeRequest())
        let token = OIDTokenResponse(request: exchange, parameters: [
            "access_token": "synthetic" as NSString, "refresh_token": refresh as NSString,
            "token_type": "Bearer" as NSString])
        return OIDAuthState(authorizationResponse: response, tokenResponse: token)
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
