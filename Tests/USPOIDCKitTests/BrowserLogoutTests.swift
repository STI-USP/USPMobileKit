#if os(iOS)
import AppAuth
import XCTest
@testable import USPOIDCKit

private final class TestBrowser: NSObject, OIDExternalUserAgent {
    var presentRequest: ((OIDEndSessionRequest, OIDExternalUserAgentSession) -> Void)?

    func present(_ request: OIDExternalUserAgentRequest, session: OIDExternalUserAgentSession) -> Bool {
        guard let request = request as? OIDEndSessionRequest, let presentRequest else { return false }
        presentRequest(request, session)
        return true
    }

    func dismiss(animated: Bool, completion: @escaping () -> Void) { completion() }
}

@MainActor
final class BrowserLogoutTests: XCTestCase {
    private let issuer = URL(string: "https://issuer.invalid/realm")!
    private let redirect = URL(string: "test.app:/signed-out")!

    private func configuration(_ endpoint: String? = "https://issuer.invalid/realm/logout") -> OIDServiceConfiguration {
        OIDServiceConfiguration(authorizationEndpoint: issuer.appendingPathComponent("auth"),
            tokenEndpoint: issuer.appendingPathComponent("token"), issuer: issuer,
            registrationEndpoint: nil, endSessionEndpoint: endpoint.flatMap(URL.init(string:)))
    }

    func testLoginPolicyDoesNotForceLoginByDefault() async {
        let shared = Pilot.request(config: configuration(), client: "test", redirect: redirect)
        let fresh = Pilot.request(config: configuration(), client: "test", redirect: redirect,
                                  policy: .reauthenticate)
        XCTAssertNil(shared.additionalParameters?["prompt"])
        XCTAssertEqual(fresh.additionalParameters?["prompt"], "login")
    }

    func testStateCorrelationAndExplicitProviderError() async {
        var states = Set<String>()
        for mode in ["success", "mismatch", "missing", "error"] {
            let browser = TestBrowser()
            let logout = BrowserLogout()
            var closed = false
            browser.presentRequest = { request, session in
                XCTAssertTrue(closed)
                XCTAssertEqual(request.idTokenHint, "synthetic")
                XCTAssertEqual(request.postLogoutRedirectURL, self.redirect)
                let state = request.state ?? ""
                XCTAssertFalse(state.isEmpty)
                XCTAssertTrue(states.insert(state).inserted)
                let returned = mode == "mismatch" ? "wrong" : state
                let query = mode == "missing" ? "" : "?state=" + returned + (mode == "error" ? "&error=denied" : "")
                let callback = URL(string: self.redirect.absoluteString + query)!
                Task { @MainActor in
                    XCTAssertFalse(logout.resume(URL(string: "test.app:/other")!))
                    if !logout.resume(callback) { session.cancel(); XCTFail() }
                    XCTAssertFalse(logout.resume(callback))
                }
            }
            let result = await logout.run(configuration: configuration(), issuer: issuer,
                hint: "synthetic", redirect: redirect, applicationLogout: { closed = true }, makeAgent: { browser })
            XCTAssertEqual(result.application, .completed)
            XCTAssertEqual(result.browser, mode == "success" ? .returned : .unconfirmed)
            XCTAssertFalse(logout.resume(redirect))
        }
    }

    func testInvalidInputsStillCloseApplication() async {
        let cases: [(OIDServiceConfiguration, String?, URL, SSOLogoutResult.Browser)] = [
            (configuration(nil), "hint", redirect, .endpointUnavailable),
            (configuration("https://other.invalid/logout"), "hint", redirect, .endpointUnavailable),
            (configuration("http://issuer.invalid/logout"), "hint", redirect, .endpointUnavailable),
            (configuration(), nil, redirect, .missingIDToken),
            (configuration(), "hint", URL(string: "http://example.invalid/out")!, .invalidRedirect),
            (configuration(), "hint", URL(string: "test.app:/out?state=x")!, .invalidRedirect)
        ]
        for (configuration, hint, url, expected) in cases {
            var count = 0
            let result = await BrowserLogout().run(configuration: configuration, issuer: issuer,
                hint: hint, redirect: url, applicationLogout: { count += 1 },
                makeAgent: { XCTFail(); return nil })
            XCTAssertEqual(count, 1)
            XCTAssertEqual(result.browser, expected)
        }
    }

    func testRevocationFailureDoesNotSuppressSSOAndCancellationIsDistinct() async {
        let browser = TestBrowser()
        browser.presentRequest = { _, session in session.cancel() }
        let result = await BrowserLogout().run(configuration: configuration(), issuer: issuer,
            hint: "hint", redirect: redirect,
            applicationLogout: { throw RevocationError.notConfirmed }, makeAgent: { browser })
        XCTAssertEqual(result.application, .revocationFailed(.notConfirmed))
        XCTAssertEqual(result.browser, .cancelled)
    }

    func testCancelDuringCleanupPreventsPresentation() async {
        let logout = BrowserLogout()
        let result = await logout.run(configuration: configuration(), issuer: issuer,
            hint: "hint", redirect: redirect,
            applicationLogout: { logout.cancel(); throw DeviceError.deactivationUnconfirmed },
            makeAgent: { XCTFail(); return nil })
        XCTAssertEqual(result.application, .deviceDeactivationUnconfirmed)
        XCTAssertEqual(result.browser, .cancelled)
    }

    func testTaskCancellationDismissesPendingFlow() async {
        let presented = AsyncStream<Void>.makeStream()
        let browser = TestBrowser()
        let logout = BrowserLogout()
        browser.presentRequest = { _, _ in presented.continuation.finish() }
        let task = Task {
            await logout.run(configuration: configuration(), issuer: issuer,
                hint: "hint", redirect: redirect, applicationLogout: {}, makeAgent: { browser })
        }
        for await _ in presented.stream {}
        task.cancel()
        let result = await task.value
        XCTAssertEqual(result.application, .completed)
        XCTAssertEqual(result.browser, .cancelled)
        XCTAssertFalse(logout.resume(redirect))
    }

    func testPresentationFailureDoesNotReopenSession() async {
        let credentials = Fake()
        let session = Session(credentials)
        let result = await BrowserLogout().run(configuration: configuration(), issuer: issuer,
            hint: "hint", redirect: redirect, applicationLogout: { try await session.revokeAndLogout() },
            makeAgent: { TestBrowser() })
        XCTAssertEqual(result.application, .completed)
        XCTAssertEqual(result.browser, .unconfirmed)
        XCTAssertFalse(session.active)
        XCTAssertTrue(credentials.cleared)
    }
}
#endif
