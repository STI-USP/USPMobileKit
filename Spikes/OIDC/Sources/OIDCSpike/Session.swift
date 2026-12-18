import Foundation

public enum SessionError: Error, Equatable {
    case signedOut, invalidGrant, unavailable, invalidConfiguration, invalidRequest, storage, http(Int)
}

@MainActor protocol Credentials {
    var current: String? { get }
    var expiration: Date? { get }
    func revoke() async throws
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

    private let now: () -> Date
    private let onEnd: (@MainActor () -> Void)?

    init(_ credentials: Credentials, onEnd: (@MainActor () -> Void)? = nil, now: @escaping () -> Date = Date.init) {
        self.onEnd = onEnd
        self.credentials = credentials
        self.now = now
    }

    private var valid: Bool {
        guard let expiration = credentials.expiration else { return false }
        return expiration > now()
    }

    func revokeAndLogout() async throws {
        guard active else { throw RevocationError.noSession }
        active = false
        defer { onEnd?() }
        let rotation = pending?.task
        var cleanupFailed = false
        do { try credentials.clear() } catch { cleanupFailed = true }
        // A rotating server may already have issued a replacement. AppAuth updates
        // its in-memory state before returning, even when this session is closed.
        _ = await rotation?.result
        if cleanupFailed {
            try? await credentials.revoke()
            throw RevocationError.localCleanupFailed
        }
        try await credentials.revoke()
    }

    func logout() throws {
        guard active else { return }
        active = false
        defer { onEnd?() }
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
        let force = !valid || (rejected != nil && rejected == credentials.current)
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
            do { try credentials.save() } catch let error as IdentityError {
                try logout()
                throw error
            } catch {
                try logout()
                throw SessionError.storage
            }
            guard valid, !token.isEmpty else { throw SessionError.unavailable }
            return token
        }
        pending = (task, force)
        return try await task.value
    }

    func read(_ send: Read) async throws -> Data {
        try await execute(retryUnauthorized: true, send).data
    }

    func execute(retryUnauthorized: Bool, _ send: Read) async throws -> APIResponse {
        try Task.checkCancellation()
        var token = try await access()
        for attempt in 0...1 {
            try Task.checkCancellation()
            guard active else { throw SessionError.signedOut }
            guard valid else { throw SessionError.unavailable }
            let (data, status) = try await send(token)
            try Task.checkCancellation()
            guard active else { throw SessionError.signedOut }
            if (200..<300).contains(status) { return APIResponse(status: status, data: data) }
            guard retryUnauthorized, status == 401, attempt == 0 else { throw SessionError.http(status) }
            token = try await access(rejected: token)
        }
        throw SessionError.unavailable
    }
}
