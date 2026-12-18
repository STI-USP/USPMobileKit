#if os(iOS)
import XCTest
import USPAuthKit
import USPOIDCKit

final class AuthSelectionTests: XCTestCase {
    @MainActor func testUnknownModeNeverInitializesEitherService() async {
        for mode in [nil, "", "OIDC", "oauth2", " oauth1"] {
            let selection = USPAuthSelection(mode: mode, makeOAuth1: {
                XCTFail("Unexpected OAuth1 initialization")
                return nil
            }, makeOIDC: {
                XCTFail("Unexpected OIDC initialization")
                return nil
            })
            XCTAssertNil(selection)
        }
    }

    @MainActor func testFactoryFailuresDoNotSelectAnotherMode() async {
        for mode in ["oauth1", "oidc"] {
            var calls: [String] = []
            let selection = USPAuthSelection(mode: mode, makeOAuth1: {
                calls.append("oauth1")
                return nil
            }, makeOIDC: {
                calls.append("oidc")
                return nil
            })
            XCTAssertNil(selection)
            XCTAssertEqual(calls, [mode])
        }
    }
}
#endif
