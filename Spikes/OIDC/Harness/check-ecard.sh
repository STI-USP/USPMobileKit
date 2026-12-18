#!/bin/bash
set -euo pipefail
consumer="${1:?Informe o checkout do e-Card}/e-Card USP"
derived="${2:?Informe o DerivedData do OIDCHarness}"
header="$derived/Build/Intermediates.noindex/OIDCHarness.build/Debug-iphonesimulator/Host.build/DerivedSources/Host-Swift.h"
test -f "$header" || { echo "Compile o Host em Debug para simulador antes de verificar." >&2; exit 1; }
xcrun --sdk iphonesimulator clang -fsyntax-only -x objective-c -fobjc-arc -fmodules -Werror \
  -target "$(uname -m)-apple-ios17.6-simulator" \
  -I "$(dirname "$header")" -I "$consumer/Core/Services/Protocols" \
  -I "$consumer/Features/Card/Domain" -I "$consumer/Features/Card/Presentation/ViewModels" - <<'OBJC'
#import <UIKit/UIKit.h>
#import "UserServiceType.h"
#import "ContainerViewModel.h"
#import "Host-Swift.h"

ECardOIDCBridge *makeECardBridge(NSURL *issuer, NSString *client, NSURL *redirect, NSURL *probe, NSError **error) {
    return [[ECardOIDCBridge alloc] initWithIssuer:issuer client:client redirect:redirect
        protectedGET:probe scopes:@[] numberClaim:@"numeroUSP" affiliationsClaim:@"vinculos" error:error];
}

// Only verifies the proposed entry point. It must not call startWithToken:.
void checkECard(ECardOIDCBridge *bridge, UIViewController *presenter, NSURL *callback) {
    if (callback && [bridge resume:callback]) return;
    [bridge ensureIdentityFromViewController:presenter completion:^(ECardOIDCIdentity *identity, NSError *error) {
        if (error || !identity.numeroUSP.length) return;
        (void)identity.nomeUsuario;
        (void)identity.quantidadeVinculos;
    }];
    NSError *error = nil;
    [bridge logoutLocallyAndReturnError:&error];
}
OBJC
