import XCTest
@testable import USPOIDCKit

final class OIDCURLTests: XCTestCase {
    func testRegisteredRedirects() throws {
        for value in ["br.usp.tests.ecardoidc:/login", "test.app:/signed-out", "https://app.invalid/login"] {
            XCTAssertTrue(OIDCURLs.isRedirect(try XCTUnwrap(URL(string: value))), value)
        }
    }

    func testInvalidRedirects() throws {
        for value in ["http://app.invalid/login", "HTTP://app.invalid/login", "file:///login",
                      "data:/login", "javascript:/login", "https:/login", "test.app:login",
                      "test.app:/login?state=old", "test.app:/login#fragment", "test..app:/login",
                      "https://user@app.invalid/login", "https://app.invalid"] {
            XCTAssertFalse(OIDCURLs.isRedirect(try XCTUnwrap(URL(string: value))), value)
        }
        let base = try XCTUnwrap(URL(string: "https://app.invalid"))
        XCTAssertFalse(OIDCURLs.isRedirect(try XCTUnwrap(URL(string: "/login", relativeTo: base))))
    }

    func testServiceURLsAllowQueryButRejectCredentialsOrFragment() throws {
        XCTAssertTrue(OIDCURLs.isHTTPS(try XCTUnwrap(URL(string: "https://api.invalid/read?v=2"))))
        for value in ["https://user@api.invalid/read", "https://api.invalid/read#fragment",
                      "https:/read", "http://api.invalid/read"] {
            XCTAssertFalse(OIDCURLs.isHTTPS(try XCTUnwrap(URL(string: value))), value)
        }
    }
}
