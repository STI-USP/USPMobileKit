#if os(iOS)
import AppAuth
import Foundation

public enum LoginPolicy: Sendable {
    case shared, reauthenticate
}

public struct SSOLogoutResult: Sendable, Equatable {
    public enum Application: Sendable, Equatable {
        case completed
        case deviceDeactivationUnconfirmed
        case revocationFailed(RevocationError)
        case unconfirmed
    }

    public enum Browser: Sendable, Equatable {
        case returned, cancelled, endpointUnavailable, missingIDToken, invalidRedirect, unconfirmed
    }

    public let application: Application
    public let browser: Browser
}

/// One instance per attempt. Never reuse a cancellation signal or a callback.
@MainActor
final class BrowserLogout {
    private var flow: OIDExternalUserAgentSession?
    private var cancelled = false

    func cancel() {
        guard !cancelled else { return }
        cancelled = true
        flow?.cancel()
    }

    func resume(_ url: URL) -> Bool {
        guard !cancelled, let flow else { return false }
        do {
            try flow.resumeExternalUserAgentFlow(url)
            return true
        } catch { return false }
    }

    func run(configuration: OIDServiceConfiguration, issuer: URL, hint: String?, redirect: URL,
             applicationLogout: () async throws -> Void,
             makeAgent: () -> OIDExternalUserAgent?) async -> SSOLogoutResult {
        let app: SSOLogoutResult.Application
        do {
            try await applicationLogout()
            app = .completed
        } catch DeviceError.deactivationUnconfirmed {
            app = .deviceDeactivationUnconfirmed
        } catch let error as RevocationError {
            app = .revocationFailed(error)
        } catch {
            app = .unconfirmed
        }
        let browser = await present(configuration: configuration, issuer: issuer, hint: hint,
                                    redirect: redirect, makeAgent: makeAgent)
        return SSOLogoutResult(application: app, browser: browser)
    }

    private func present(configuration: OIDServiceConfiguration, issuer: URL, hint: String?,
                         redirect: URL, makeAgent: () -> OIDExternalUserAgent?) async -> SSOLogoutResult.Browser {
        guard !cancelled, !Task.isCancelled else { return .cancelled }
        guard configuration.issuer == issuer, let endpoint = configuration.endSessionEndpoint,
              trustedProviderEndpoint(endpoint, issuer: issuer) else { return .endpointUnavailable }
        guard let hint, !hint.isEmpty else { return .missingIDToken }
        guard let scheme = redirect.scheme?.lowercased(), redirect.baseURL == nil,
              !["http", "file", "data", "javascript"].contains(scheme),
              scheme != "https" || redirect.host?.isEmpty == false,
              redirect.user == nil, redirect.password == nil, redirect.query == nil,
              redirect.fragment == nil, !redirect.path.isEmpty else { return .invalidRedirect }
        guard let agent = makeAgent() else { return .unconfirmed }
        let request = OIDEndSessionRequest(configuration: configuration, idTokenHint: hint,
            postLogoutRedirectURL: redirect, additionalParameters: nil)
        guard let state = request.state, !state.isEmpty else { return .unconfirmed }
        defer { flow = nil }
        let result: SSOLogoutResult.Browser = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                flow = OIDAuthorizationService.present(request, externalUserAgent: agent) { response, error in
                    if let error = error as NSError?, error.domain == OIDGeneralErrorDomain,
                       error.code == OIDErrorCode.userCanceledAuthorizationFlow.rawValue ||
                       error.code == OIDErrorCode.programCanceledAuthorizationFlow.rawValue {
                        continuation.resume(returning: .cancelled)
                    } else if error == nil, let response, response.state == state,
                              response.additionalParameters?["error"] == nil {
                        continuation.resume(returning: .returned)
                    } else {
                        continuation.resume(returning: .unconfirmed)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in self.cancel() }
        }
        return cancelled || Task.isCancelled ? .cancelled : result
    }
}
#endif
