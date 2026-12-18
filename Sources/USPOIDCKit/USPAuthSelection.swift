#if os(iOS)
import Foundation
import USPAuthKit

/// Compose once per app variant, before configuring either service or registering push.
/// Only the selected factory runs. A missing service never activates the other flow.
@MainActor
@objc(USPAuthSelection)
public final class USPAuthSelection: NSObject {
    @objc public let oauth1: USPAuthService?
    @objc public let oidc: USPAuthClient?

    /// Accepts exactly "oauth1" or "oidc" from trusted app configuration.
    @objc(initWithMode:makeOAuth1:makeOIDC:)
    public init?(mode: String?, makeOAuth1: () -> USPAuthService?, makeOIDC: () -> USPAuthClient?) {
        switch mode {
        case "oauth1":
            guard let service = makeOAuth1() else { return nil }
            oauth1 = service
            oidc = nil
        case "oidc":
            guard let client = makeOIDC() else { return nil }
            oauth1 = nil
            oidc = client
        default:
            return nil
        }
        super.init()
    }

    /// OAuth1 owns its browser. Leave unrelated URLs to the app's router.
    @objc public func resume(_ url: URL) -> Bool {
        oidc?.resume(url) ?? false
    }
}
#endif
