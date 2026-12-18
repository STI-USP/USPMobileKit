import Foundation

/// The host owns Firebase and must handle token deletion when notified.
public struct DeviceConfiguration {
    let app: String
    let version: String
    let onTokenRemovalRequired: @MainActor () -> Void

    public init(app: String, version: String, onTokenRemovalRequired: @escaping @MainActor () -> Void) {
        self.app = app
        self.version = version
        self.onTokenRemovalRequired = onTokenRemovalRequired
    }
}

public enum DeviceError: Error, Equatable {
    case notConfigured, invalidMetadata, installationUnavailable, deactivationUnconfirmed
}

@MainActor
struct Installation {
    let directory: URL

    func identifier(create: Bool) throws -> UUID? {
        var file = directory.appendingPathComponent("installation-id")
        do {
            if !FileManager.default.fileExists(atPath: file.path) {
                guard create else { return nil }
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data(UUID().uuidString.utf8).write(to: file, options: .atomic)
            }
            let value = try String(contentsOf: file, encoding: .utf8)
            guard let id = UUID(uuidString: value) else { throw DeviceError.installationUnavailable }
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try file.setResourceValues(flags)
            return id
        } catch {
            throw DeviceError.installationUnavailable
        }
    }
}

@MainActor
final class DeviceRegistry {
    private struct Payload: Encodable {
        let app: String
        let plataforma = "ios"
        let versao: String
        let tokenFCM: String
    }

    private let installation: Installation
    private let configuration: DeviceConfiguration
    private let api: AuthenticatedAPI
    private var tail: Task<Void, Error>?
    private var closing = false

    init(configuration: DeviceConfiguration, api: AuthenticatedAPI, directory: URL) {
        self.configuration = configuration
        self.api = api
        self.installation = Installation(directory: directory)
    }

    func register(token: String, session: Session) async throws {
        guard session.active, !closing else { throw SessionError.signedOut }
        guard [token, configuration.app, configuration.version].allSatisfy({
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else { throw DeviceError.invalidMetadata }
        try Task.checkCancellation()
        let previous = tail
        let task = Task {
            // A failed update must not prevent the next token from being registered.
            _ = await previous?.result
            try Task.checkCancellation()
            guard session.active else { throw SessionError.signedOut }
            guard let id = try installation.identifier(create: true) else {
                throw DeviceError.installationUnavailable
            }
            let payload = Payload(app: configuration.app, versao: configuration.version, tokenFCM: token)
            _ = try await api.send(.put(json: JSONEncoder().encode(payload)),
                                   path: ["dispositivos", id.uuidString], query: [], session: session)
        }
        tail = task
        try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func revokeAndLogout(session: Session) async throws {
        guard session.active, !closing else { throw RevocationError.noSession }
        closing = true
        defer { closing = false }
        _ = await tail?.result
        tail = nil
        var failed = false
        do {
            if let id = try installation.identifier(create: false) {
                _ = try await api.send(.delete, path: ["dispositivos", id.uuidString],
                                       query: [], session: session)
            }
        } catch {
            failed = true
        }
        // A failed refresh during DELETE may already have ended the session.
        if session.active { try await session.revokeAndLogout() }
        if failed { throw DeviceError.deactivationUnconfirmed }
    }
}
