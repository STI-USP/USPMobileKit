import Foundation

enum SessionError: Error, Equatable {
    case signedOut, invalidGrant, unavailable, invalidConfiguration, storage, http(Int)
}

@MainActor protocol Credentials {
    var current: String? { get }
    func fresh(force: Bool) async throws -> String
    func save() throws
    func clear() throws
}

@MainActor
final class Session {
    typealias Read = (String) async throws -> (Data, Int)
    private let credentials: Credentials
    private var pending: (task: Task<String, Error>, forced: Bool)?
    private(set) var active = true

    init(_ credentials: Credentials) { self.credentials = credentials }

    func logout() throws {
        active = false
        pending?.task.cancel()
        try credentials.clear()
    }

    private func access(rejected: String? = nil) async throws -> String {
        guard active else { throw SessionError.signedOut }
        if let pending {
            let value = try await pending.task.value
            guard active else { throw SessionError.signedOut }
            // A normal cache read may have overlapped the first 401.
            if !pending.forced && rejected == value {
                return try await access(rejected: rejected)
            }
            return value
        }
        // A late 401 for the previous token must not rotate its replacement.
        let force = rejected != nil && rejected == credentials.current
        let task = Task { () throws -> String in
            defer { pending = nil }
            guard active else { throw SessionError.signedOut }
            let token: String
            do {
                token = try await credentials.fresh(force: force)
            } catch SessionError.invalidGrant {
                guard active else { throw SessionError.signedOut }
                try logout()
                throw SessionError.invalidGrant
            }
            guard active else { throw SessionError.signedOut }
            do { try credentials.save() } catch {
                try logout()
                throw SessionError.storage
            }
            return token
        }
        pending = (task, force)
        return try await task.value
    }

    func read(_ send: Read) async throws -> Data {
        var token = try await access()
        for attempt in 0...1 {
            try Task.checkCancellation()
            guard active else { throw SessionError.signedOut }
            let (data, status) = try await send(token)
            guard active else { throw SessionError.signedOut }
            if (200..<300).contains(status) { return data }
            guard status == 401, attempt == 0 else { throw SessionError.http(status) }
            token = try await access(rejected: token)
        }
        throw SessionError.unavailable
    }
}
