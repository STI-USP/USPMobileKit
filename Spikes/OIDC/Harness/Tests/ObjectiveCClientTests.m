#import <XCTest/XCTest.h>
@import USPAuthKit;
@import USPOIDCKit;

@interface ObjectiveCClientTests : XCTestCase
@end

@implementation ObjectiveCClientTests
- (void)testRejectsAmbiguousClaimsBeforeOpeningSession {
    NSError *error = nil;
    USPAuthClient *client = [[USPAuthClient alloc]
        initWithIssuer:[NSURL URLWithString:@"https://issuer.invalid"]
        client:@"test" redirect:[NSURL URLWithString:@"test.app:/callback"]
        protectedGET:[NSURL URLWithString:@"https://api.invalid/check"]
        scopes:@[] numberClaim:@"same" affiliationsClaim:@"same" error:&error];
    XCTAssertNil(client);
    XCTAssertNotNil(error);
    XCTAssertFalse([USPVerifiedIdentity instancesRespondToSelector:NSSelectorFromString(@"wsuserid")]);
}

- (void)testOAuth1VariantDoesNotStartOIDCOrConsumeRedirect {
    __block NSUInteger calls = 0;
    USPAuthSelection *selection = [[USPAuthSelection alloc] initWithMode:@"oauth1" makeOAuth1:^{
        calls++;
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:NSUUID.UUID.UUIDString];
        return [[USPAuthService alloc] initWithUserDefaults:defaults];
    } makeOIDC:^USPAuthClient *{
        XCTFail(@"OAuth1 must not initialize OIDC");
        return nil;
    }];
    XCTAssertEqual(calls, 1u);
    XCTAssertNotNil(selection.oauth1);
    XCTAssertNil(selection.oidc);
    XCTAssertFalse([selection resume:[NSURL URLWithString:@"br.usp.tests.ecardoidc:/login"]]);
}
@end
