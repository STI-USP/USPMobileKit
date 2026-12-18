import XCTest
@testable import USPOIDCKit

@MainActor
final class AuthenticatedAPITests: XCTestCase {
    private let base = URL(string: "https://api.invalid/mobile/v1")!

    func testGETEncodesPathAndQueryAndReplacesBearer() async throws {
        let credentials = Fake()
        var requests: [URLRequest] = []
        let api = AuthenticatedAPI(base: base) { request in
            requests.append(request)
            return requests.count == 1 ? (Data(), 401) : (Data([42]), 200)
        }
        let result = try await api.send(.get, path: ["avisos", "São Paulo"],
            query: [URLQueryItem(name: "q", value: "a+b&c")], session: Session(credentials))
        XCTAssertEqual(result.data, Data([42]))
        XCTAssertEqual(result.status, 200)
        XCTAssertEqual(credentials.rotations, 1)
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests.map { $0.value(forHTTPHeaderField: "Authorization") },
                       ["Bearer initial", "Bearer new"])
        for request in requests {
            XCTAssertEqual(request.url?.absoluteString,
                           "https://api.invalid/mobile/v1/avisos/S%C3%A3o%20Paulo?q=a%2Bb%26c")
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertNil(request.httpBody)
            XCTAssertFalse(request.httpShouldHandleCookies)
            XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        }
    }

    func testWritesAreNeverReplayed() async {
        let body = Data("{}".utf8)
        let operations: [(APIOperation, String)] = [
            (.post(json: body), "POST"), (.put(json: body), "PUT"),
            (.patch(json: body), "PATCH"), (.delete, "DELETE")
        ]
        for (operation, method) in operations {
            let credentials = Fake()
            var calls = 0
            let api = AuthenticatedAPI(base: base) { request in
                calls += 1
                XCTAssertEqual(request.httpMethod, method)
                XCTAssertEqual(request.httpBody, method == "DELETE" ? nil : body)
                XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"),
                               method == "DELETE" ? nil : "application/json")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer initial")
                return (Data(), 401)
            }
            do {
                _ = try await api.send(operation, path: ["items"], query: [], session: Session(credentials))
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, .http(401)) }
            XCTAssertEqual(calls, 1)
            XCTAssertEqual(credentials.rotations, 0)
        }
    }

    func testUnsafeRoutesRejectedBeforeTokenAccess() async {
        let credentials = Fake()
        credentials.expired = true
        let session = Session(credentials)
        for path in ["", ".", "..", "../other", "https://other.invalid", "//host", "%2e%2e",
                     "a/b", "a\\b", "a?b", "a#b", "a\nb"] {
            let api = AuthenticatedAPI(base: base) { _ in XCTFail(); return (Data(), 200) }
            do {
                _ = try await api.send(.get, path: [path], query: [], session: session)
                XCTFail(path)
            } catch { XCTAssertEqual(error as? SessionError, .invalidRequest) }
        }
        XCTAssertEqual(credentials.rotations, 0)
    }

    func testOriginalEndpointWithQueryIsPreservedAndCannotBeExtended() async throws {
        let endpoint = URL(string: "https://api.invalid/read?version=1")!
        let api = AuthenticatedAPI(base: endpoint) { request in
            XCTAssertEqual(request.url, endpoint)
            return (Data(), 204)
        }
        let session = Session(Fake())
        let response = try await api.send(.get, path: [], query: [], session: session)
        XCTAssertEqual(response.status, 204)
        do {
            _ = try await api.send(.get, path: ["more"], query: [], session: session)
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .invalidRequest) }
    }

    func testTransportErrorsAndCancellation() async {
        for cancelled in [false, true] {
            let api = AuthenticatedAPI(base: base) { _ in
                throw URLError(cancelled ? .cancelled : .timedOut)
            }
            do {
                _ = try await api.send(.get, path: [], query: [], session: Session(Fake()))
                XCTFail()
            } catch {
                if cancelled { XCTAssertTrue(error is CancellationError) }
                else { XCTAssertEqual(error as? SessionError, .unavailable) }
            }
        }
    }

    func testLateResponseAfterLogoutIsDiscarded() async {
        let session = Session(Fake())
        let api = AuthenticatedAPI(base: base) { _ in
            try session.logout()
            return (Data([1]), 200)
        }
        do {
            _ = try await api.send(.get, path: [], query: [], session: session)
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .signedOut) }
    }

    func testNonRetryableStatusesAndSecond401() async {
        for status in [301, 401, 403, 500] {
            var calls = 0
            let api = AuthenticatedAPI(base: base) { _ in
                calls += 1
                return (Data(), status)
            }
            do {
                _ = try await api.send(.get, path: [], query: [], session: Session(Fake()))
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, .http(status)) }
            XCTAssertEqual(calls, status == 401 ? 2 : 1)
        }
    }

    func testRedirectDelegateDeclinesCrossOriginRequest() throws {
        let client = URLSession(configuration: .ephemeral)
        defer { client.invalidateAndCancel() }
        let destination = URL(string: "https://other.invalid")!
        let response = try XCTUnwrap(HTTPURLResponse(url: base, statusCode: 307,
            httpVersion: nil, headerFields: ["Location": destination.absoluteString]))
        var invoked = false
        NoRedirect().urlSession(client, task: client.dataTask(with: base),
            willPerformHTTPRedirection: response, newRequest: URLRequest(url: destination)) { request in
                XCTAssertNil(request)
                invoked = true
            }
        XCTAssertTrue(invoked)
    }

    func testCancellationDuring401SkipsRefresh() async {
        let credentials = Fake()
        let api = AuthenticatedAPI(base: base) { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            return (Data(), 401)
        }
        let call = Task {
            try await api.send(.get, path: [], query: [], session: Session(credentials))
        }
        do {
            _ = try await call.value
            XCTFail()
        } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(credentials.rotations, 0)
    }
}
