import XCTest
import USPAuthKit
import USPOIDCKit

final class OIDCConsumerTests: XCTestCase {
    func testOIDCIdentityExposesSharedProfileType() {
        let profile: KeyPath<InstitutionalIdentity, USPAuthUser> = \.user
        XCTAssertEqual(profile, \InstitutionalIdentity.user)
    }
}
