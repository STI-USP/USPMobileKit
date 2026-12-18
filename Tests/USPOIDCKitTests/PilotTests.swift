#if os(iOS)
import AppAuth
import XCTest
@testable import USPOIDCKit

final class PilotTests: XCTestCase {
    @MainActor func testPublicClientUsesFreshPKCEStateAndNonce() async throws {
        let config = OIDServiceConfiguration(
            authorizationEndpoint: URL(string: "https://example.invalid/authorize")!,
            tokenEndpoint: URL(string: "https://example.invalid/token")!)
        let requests = (0..<2).map { _ in
            Pilot.request(config: config, client: "test", redirect: URL(string: "test.app:/callback")!)
        }
        let first = requests[0]
        XCTAssertNil(first.clientSecret)
        XCTAssertEqual(first.codeChallengeMethod, "S256")
        XCTAssertNotNil(first.codeChallenge)
        XCTAssertNotNil(first.codeVerifier)
        XCTAssertNotEqual(first.codeVerifier, requests[1].codeVerifier)
        XCTAssertNotNil(first.state)
        XCTAssertNotEqual(first.state, requests[1].state)
        XCTAssertNotNil(first.nonce)
        XCTAssertNotEqual(first.nonce, requests[1].nonce)
    }
}
#endif
