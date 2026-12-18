#import <XCTest/XCTest.h>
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
@end
