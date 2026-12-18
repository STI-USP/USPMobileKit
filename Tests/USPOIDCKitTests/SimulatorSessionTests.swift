#if DEBUG && os(iOS) && targetEnvironment(simulator)
import UIKit
import XCTest
import USPOIDCKit

final class SimulatorSessionTests: XCTestCase {
    @MainActor func testSimulatedAccessIsLocalToOneClient() async throws {
        let presenter = UIViewController()
        let client = USPAuthClient.simulated(denyingRead: false)
        XCTAssertFalse(client.hasLocalSession)
        let first = try await client.verify(from: presenter)
        let next = try await client.verify(from: presenter)
        XCTAssertEqual(first.quantidadeVinculos, 2)
        XCTAssertEqual(first.numeroUSP, next.numeroUSP)
        XCTAssertTrue(client.hasLocalSession)
        XCTAssertFalse(USPAuthClient.simulated(denyingRead: false).hasLocalSession)
        try client.logoutLocally()
        XCTAssertFalse(client.hasLocalSession)
    }

    @MainActor func testDeniedGETNeverReleasesIdentity() async throws {
        let client = USPAuthClient.simulated(denyingRead: true)
        do {
            _ = try await client.verify(from: UIViewController())
            XCTFail("Denied GET must fail verification")
        } catch {
            XCTAssertEqual(error as? SessionError, .http(403))
        }
        XCTAssertTrue(client.hasLocalSession)
        try client.logoutLocally()
        XCTAssertFalse(client.hasLocalSession)
    }
}
#endif
