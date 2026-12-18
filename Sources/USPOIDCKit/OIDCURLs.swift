import Foundation

enum OIDCURLs {
    static func isHTTPS(_ url: URL) -> Bool {
        url.baseURL == nil && url.scheme?.lowercased() == "https" &&
            url.host?.isEmpty == false && url.user == nil && url.password == nil && url.fragment == nil
    }

    /// Registered destinations only. The actual browser response carries protocol parameters.
    static func isRedirect(_ url: URL) -> Bool {
        guard url.baseURL == nil, let scheme = url.scheme?.lowercased(),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.hasPrefix("/") else { return false }
        if scheme == "https" { return isHTTPS(url) }
        // Private-use schemes follow the reverse-domain convention used by the iOS clients.
        let labels = scheme.split(separator: ".", omittingEmptySubsequences: false)
        return labels.count > 1 && labels.allSatisfy { !$0.isEmpty }
    }
}
