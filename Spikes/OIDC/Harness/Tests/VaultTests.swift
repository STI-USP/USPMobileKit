import XCTest
@testable import OIDCSpike

final class VaultTests: XCTestCase {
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
}
