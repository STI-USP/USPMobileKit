import XCTest
import UIKit
@testable import USPOIDCKit

final class VaultTests: XCTestCase {
    @MainActor func testDeviceRegistrationIsOptionalAndRequiresLogin() async throws {
        let issuer = URL(string: "https://issuer.invalid")!
        let redirect = URL(string: "test.app:/callback")!
        let api = URL(string: "https://api.invalid/mobile")!
        let client = UUID().uuidString
        let basic = try Pilot(issuer: issuer, client: client, redirect: redirect, api: api)
        let config = DeviceConfiguration(app: "test", version: "1") { XCTFail() }
        let enabled = try Pilot(issuer: issuer, client: client, redirect: redirect, api: api, devices: config)
        do {
            try await basic.registerDevice(fcmToken: "example")
            XCTFail()
        } catch { XCTAssertEqual(error as? DeviceError, .notConfigured) }
        do {
            try await enabled.registerDevice(fcmToken: "example")
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .signedOut) }
    }

    @MainActor func testSSORequiresAnActiveSession() async throws {
        let pilot = try Pilot(issuer: URL(string: "https://issuer.invalid")!,
                              client: UUID().uuidString, redirect: URL(string: "test.app:/callback")!,
                              api: URL(string: "https://api.invalid/mobile")!)
        let redirect = URL(string: "test.app:/signed-out")!
        do {
            _ = try await pilot.logoutIncludingSSO(from: UIViewController(), postLogoutRedirect: redirect)
            XCTFail()
        } catch { XCTAssertEqual(error as? RevocationError, .noSession) }
        XCTAssertFalse(pilot.resume(redirect))
        XCTAssertFalse(pilot.hasLocalSession)
    }

    func testKeychainRotationAndRemoval() throws {
        let vault = Vault(account: UUID().uuidString)
        defer { try? vault.clear() }
        XCTAssertNil(try vault.load())
        try vault.write(Data([1]))
        XCTAssertEqual(try vault.load(), Data([1]))
        try vault.write(Data([2]))
        XCTAssertEqual(try vault.load(), Data([2]))
        try vault.clear()
        XCTAssertNil(try vault.load())
    }

    @MainActor func testPilotRecoversOnlyItsOwnCorruptedItem() async throws {
        let issuer = URL(string: "https://issuer.invalid")!
        let redirect = URL(string: "test.app:/callback")!
        let api = URL(string: "https://api.invalid/read")!
        let client = UUID().uuidString
        let scope = SessionScope(issuer: issuer, client: client, redirect: redirect, api: api)
        let vault = Vault(account: try scope.account)
        defer { try? vault.clear() }
        try vault.write(Data([0, 1]))
        let other = try Pilot(issuer: issuer, client: UUID().uuidString, redirect: redirect, api: api)
        XCTAssertFalse(other.hasLocalSession)
        XCTAssertNotNil(try vault.load())
        let pilot = try Pilot(issuer: issuer, client: client, redirect: redirect, api: api)
        XCTAssertFalse(pilot.hasLocalSession)
        XCTAssertNil(try vault.load())
        try pilot.logoutLocally()
        XCTAssertThrowsError(try pilot.identity()) {
            XCTAssertEqual($0 as? SessionError, .signedOut)
        }
    }
}
