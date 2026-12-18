import Foundation

public enum RevocationError: Error, Equatable {
    case noSession, endpointUnavailable, notConfirmed, localCleanupFailed
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

func trustedProviderEndpoint(_ url: URL, issuer: URL) -> Bool {
    guard url.scheme == "https", issuer.scheme == "https",
          let host = url.host, !host.isEmpty, host.lowercased() == issuer.host?.lowercased(),
          (url.port ?? 443) == (issuer.port ?? 443),
          url.user == nil, url.password == nil, url.fragment == nil else { return false }
    return true
}

struct Revocation {
    let issuer: URL
    let client: String
    let endpoint: String?

    func send(token: String, using transport: (URLRequest) async throws -> Int = post) async throws {
        guard let endpoint, let url = URL(string: endpoint),
              trustedProviderEndpoint(url, issuer: issuer),
              !token.isEmpty else { throw RevocationError.endpointUnavailable }

        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard let value = token.addingPercentEncoding(withAllowedCharacters: safe),
              let id = client.addingPercentEncoding(withAllowedCharacters: safe) else {
            throw RevocationError.notConfirmed
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("token=\(value)&token_type_hint=refresh_token&client_id=\(id)".utf8)
        // Never propagate transport errors containing request details.
        guard (try? await transport(request)) == 200 else { throw RevocationError.notConfirmed }
    }

    private static func post(_ request: URLRequest) async throws -> Int {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (_, response) = try await session.data(for: request, delegate: NoRedirect())
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}
