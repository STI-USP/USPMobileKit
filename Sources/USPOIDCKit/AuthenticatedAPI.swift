import Foundation

public enum APIOperation: Sendable {
    case get
    case post(json: Data)
    case put(json: Data)
    case patch(json: Data)
    case delete

    fileprivate var method: String {
        switch self {
        case .get: return "GET"
        case .post: return "POST"
        case .put: return "PUT"
        case .patch: return "PATCH"
        case .delete: return "DELETE"
        }
    }
}

public struct APIResponse: Sendable {
    public let status: Int
    public let data: Data
}

@MainActor
struct AuthenticatedAPI {
    typealias Transport = (URLRequest) async throws -> (Data, Int)
    private let base: URL
    private let transport: Transport

    init(base: URL) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        let client = URLSession(configuration: configuration)
        self.init(base: base) { request in
            let (data, response) = try await client.data(for: request, delegate: NoRedirect())
            guard let http = response as? HTTPURLResponse else { throw SessionError.unavailable }
            return (data, http.statusCode)
        }
    }

    init(base: URL, transport: @escaping Transport) {
        self.base = base
        self.transport = transport
    }

    private func destination(path: [String], query: [URLQueryItem]) throws -> URL {
        guard var parts = URLComponents(url: base, resolvingAgainstBaseURL: false),
              parts.scheme == "https", parts.host?.isEmpty == false,
              parts.user == nil, parts.password == nil, parts.fragment == nil else {
            throw SessionError.invalidRequest
        }
        // Keep the exact configured URL for the original Pilot.read() contract.
        if path.isEmpty && query.isEmpty { return base }
        guard parts.query == nil else { throw SessionError.invalidRequest }
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let forbidden = CharacterSet(charactersIn: "/\\%?#:").union(.controlCharacters)
        for segment in path {
            guard !segment.isEmpty, segment != ".", segment != "..",
                  segment.rangeOfCharacter(from: forbidden) == nil,
                  let encoded = segment.addingPercentEncoding(withAllowedCharacters: safe) else {
                throw SessionError.invalidRequest
            }
            if !parts.percentEncodedPath.hasSuffix("/") { parts.percentEncodedPath += "/" }
            parts.percentEncodedPath += encoded
        }
        if !query.isEmpty {
            parts.queryItems = query
            // Some servers parse '+' as a space in query parameters.
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url else { throw SessionError.invalidRequest }
        return url
    }

    func send(_ operation: APIOperation, path: [String], query: [URLQueryItem],
              session: Session) async throws -> APIResponse {
        let url = try destination(path: path, query: query)
        var template = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        template.httpMethod = operation.method
        template.httpShouldHandleCookies = false
        template.setValue("application/json", forHTTPHeaderField: "Accept")
        switch operation {
        case .post(let json), .put(let json), .patch(let json):
            template.httpBody = json
            template.setValue("application/json", forHTTPHeaderField: "Content-Type")
        case .get, .delete:
            break
        }
        return try await session.execute(retryUnauthorized: operation.method == "GET") { token in
            var request = template
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            do {
                return try await transport(request)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch {
                throw SessionError.unavailable
            }
        }
    }
}
