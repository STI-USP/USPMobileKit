import XCTest
@testable import USPOIDCKit

final class RevocationTests: XCTestCase {
    private func request(_ endpoint: String?) -> Revocation {
        Revocation(issuer: URL(string: "https://issuer.invalid/realm")!,
                   client: "test+app", endpoint: endpoint)
    }

    func testFormForPublicClient() async throws {
        try await request("https://issuer.invalid/revoke").send(token: "a+b&c=") { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(String(data: request.httpBody!, encoding: .utf8),
                           "token=a%2Bb%26c%3D&token_type_hint=refresh_token&client_id=test%2Bapp")
            return 200
        }
    }

    func testUntrustedEndpointsNeverReceiveToken() async {
        for endpoint in [nil, "http://issuer.invalid", "https://other.invalid",
                         "https://issuer.invalid:444", "https://user@issuer.invalid"] {
            do {
                try await request(endpoint).send(token: "synthetic") { _ in XCTFail(); return 200 }
                XCTFail()
            } catch { XCTAssertEqual(error as? RevocationError, .endpointUnavailable) }
        }
    }

    func testRedirectServerFailureAndTransportFailureAreUnconfirmed() async {
        for status in [302, 503, 0] {
            do {
                try await request("https://issuer.invalid/revoke").send(token: "synthetic") { _ in
                    if status == 0 { throw URLError(.notConnectedToInternet) }
                    return status
                }
                XCTFail()
            } catch { XCTAssertEqual(error as? RevocationError, .notConfirmed) }
        }
    }
}
