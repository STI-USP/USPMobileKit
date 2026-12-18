#!/bin/bash
set -euo pipefail
consumer="${1:?Informe o checkout do e-Card}/e-Card USP"
derived="${2:?Informe o DerivedData do OIDCHarness}"
modules="$derived/Build/Intermediates.noindex/GeneratedModuleMaps-iphonesimulator"
header="$modules/USPOIDCKit-Swift.h"
test -f "$header" || { echo "Compile o Host em Debug para simulador antes de verificar." >&2; exit 1; }
xcrun --sdk iphonesimulator clang -fsyntax-only -x objective-c -fobjc-arc -fmodules -Werror \
  -target "$(uname -m)-apple-ios17.6-simulator" \
  -I "$modules" -fmodule-map-file="$modules/USPAuthKit.modulemap" \
  -fmodule-map-file="$modules/USPOIDCKit.modulemap" -I "$consumer/Core/Services/Protocols" \
  -I "$consumer/Features/Card/Domain" -I "$consumer/Features/Card/Presentation/ViewModels" - <<'OBJC'
#import <UIKit/UIKit.h>
#import "UserServiceType.h"
#import "ContainerViewModel.h"
@import USPAuthKit;
@import USPOIDCKit;

USPAuthClient *makeECardBridge(NSURL *issuer, NSString *client, NSURL *redirect, NSURL *probe, NSError **error) {
    return [[USPAuthClient alloc] initWithIssuer:issuer client:client redirect:redirect
        protectedGET:probe scopes:@[] numberClaim:@"numeroUSP" affiliationsClaim:@"vinculos" error:error];
}

// Only verifies the proposed entry point. It must not call startWithToken:.
void checkECard(USPAuthClient *bridge, UIViewController *presenter, NSURL *callback) {
    if (callback && [bridge resume:callback]) return;
    [bridge ensureIdentityFromViewController:presenter completion:^(USPVerifiedIdentity *identity, NSError *error) {
        if (error || !identity.numeroUSP.length) return;
        (void)identity.nomeUsuario;
        (void)identity.quantidadeVinculos;
    }];
    (void)bridge.hasLocalSession;
    NSError *error = nil;
    [bridge logoutLocallyAndReturnError:&error];
}
void checkExit(USPAuthClient *client, UIViewController *presenter, NSURL *redirect, BOOL shared) {
    if (shared) {
        [client logoutIncludingSSOFromViewController:presenter postLogoutRedirect:redirect
             completion:^(BOOL revoked, BOOL returned, NSError *error) {}];
    } else {
        [client revokeAndLogoutWithCompletion:^(NSError *error) {}];
    }
}
OBJC
