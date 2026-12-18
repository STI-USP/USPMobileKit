import XCTest
@testable import USPOIDCKit

@MainActor
final class DeviceTests: XCTestCase {
    private func directory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func registry(_ directory: URL, _ transport: @escaping AuthenticatedAPI.Transport) -> DeviceRegistry {
        let api = AuthenticatedAPI(base: URL(string: "https://api.invalid/mobile")!, transport: transport)
        return DeviceRegistry(configuration: DeviceConfiguration(app: "test", version: "1") {},
                              api: api, directory: directory)
    }

    func testInstallationSurvivesReopeningAndChangesWithContainer() async throws {
        let folder = directory()
        let installation = Installation(directory: folder)
        XCTAssertNil(try installation.identifier(create: false))
        let first = try XCTUnwrap(installation.identifier(create: true))
        XCTAssertEqual(try Installation(directory: folder).identifier(create: false), first)
        XCTAssertNotEqual(try Installation(directory: directory()).identifier(create: true), first)
        let file = folder.appendingPathComponent("installation-id")
        XCTAssertEqual(try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        try Data([0]).write(to: file)
        XCTAssertThrowsError(try installation.identifier(create: true))
    }

    func testRotationRetryAndAccountSwitchKeepOnlyInstallation() async throws {
        let folder = directory()
        var requests: [URLRequest] = []
        let devices = registry(folder) { request in
            requests.append(request)
            return (Data(), requests.count == 1 ? 503 : 204)
        }
        let first = Session(Fake())
        do {
            try await devices.register(token: "a", session: first)
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .http(503)) }
        XCTAssertTrue(first.active)
        try await devices.register(token: "a", session: first)
        try await devices.register(token: "b", session: first)
        try await devices.revokeAndLogout(session: first)
        let other = Fake()
        other.current = "other"
        try await devices.register(token: "c", session: Session(other))
        XCTAssertEqual(requests.map(\.httpMethod), ["PUT", "PUT", "PUT", "DELETE", "PUT"])
        let id = try XCTUnwrap(Installation(directory: folder).identifier(create: false))
        XCTAssertTrue(requests.allSatisfy { $0.url?.path == "/mobile/dispositivos/" + id.uuidString })
        XCTAssertEqual(requests.last?.value(forHTTPHeaderField: "Authorization"), "Bearer other")
        XCTAssertEqual(requests.first?.value(forHTTPHeaderField: "Authorization"), "Bearer initial")
        for (request, token) in zip(requests.filter { $0.httpMethod == "PUT" }, ["a", "a", "b", "c"]) {
            let body = try JSONDecoder().decode([String: String].self, from: XCTUnwrap(request.httpBody))
            XCTAssertEqual(body, ["app": "test", "versao": "1", "plataforma": "ios", "tokenFCM": token])
        }
    }

    func testOrderedUpdatesFinishBeforeDeactivationAndRevocation() async throws {
        let fake = Fake()
        var notifications = 0
        let session = Session(fake, onEnd: { notifications += 1 })
        var events: [String] = []
        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        let devices = registry(directory()) { request in
            XCTAssertTrue(fake.revoked.isEmpty)
            if let data = request.httpBody {
                let body = try JSONDecoder().decode([String: String].self, from: data)
                if body["tokenFCM"] == "old" {
                    entered.continuation.finish()
                    for await _ in release.stream {}
                }
                events.append(body["tokenFCM"]!)
            } else {
                events.append("delete")
            }
            return (Data(), 200)
        }
        let old = Task { try await devices.register(token: "old", session: session) }
        for await _ in entered.stream {}
        // The main actor releases the first PUT only once the second is waiting.
        Task { release.continuation.finish() }
        try await devices.register(token: "new", session: session)
        try await old.value
        try await devices.revokeAndLogout(session: session)
        XCTAssertEqual(events, ["old", "new", "delete"])
        XCTAssertEqual(fake.revoked.count, 1)
        XCTAssertEqual(notifications, 1)
        XCTAssertTrue(fake.cleared)
    }

    func testLogoutWaitsForOutstandingRegistration() async throws {
        let session = Session(Fake())
        let entered = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        var completed: [String] = []
        let devices = registry(directory()) { request in
            if request.httpMethod == "PUT" {
                entered.continuation.finish()
                for await _ in release.stream {}
            }
            completed.append(request.httpMethod!)
            return (Data(), 204)
        }
        let registration = Task { try await devices.register(token: "a", session: session) }
        for await _ in entered.stream {}
        Task { release.continuation.finish() }
        try await devices.revokeAndLogout(session: session)
        try await registration.value
        XCTAssertEqual(completed, ["PUT", "DELETE"])
    }

    func testFailedDeleteStillRevokesAndNotifies() async throws {
        var notified = false
        let fake = Fake()
        let session = Session(fake, onEnd: { notified = true })
        let devices = registry(directory()) { (Data(), $0.httpMethod == "DELETE" ? 503 : 200) }
        try await devices.register(token: "a", session: session)
        do {
            try await devices.revokeAndLogout(session: session)
            XCTFail()
        } catch { XCTAssertEqual(error as? DeviceError, .deactivationUnconfirmed) }
        XCTAssertTrue(notified)
        XCTAssertTrue(fake.cleared)
        XCTAssertEqual(fake.revoked.count, 1)
    }

    func testInvalidGrantAndInactiveSessionNeverSend() async throws {
        let fake = Fake()
        fake.failure = .invalidGrant
        var notifications = 0
        let session = Session(fake, onEnd: { notifications += 1 })
        let devices = registry(directory()) { _ in XCTFail(); return (Data(), 200) }
        for expected in [SessionError.invalidGrant, .signedOut] {
            do {
                try await devices.register(token: "a", session: session)
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, expected) }
        }
        XCTAssertEqual(notifications, 1)
    }

    func testEmptyTokenAndLocalLogoutDoNotRegister() async throws {
        var notifications = 0
        let session = Session(Fake(), onEnd: { notifications += 1 })
        let devices = registry(directory()) { _ in XCTFail(); return (Data(), 200) }
        do {
            try await devices.register(token: " ", session: session)
            XCTFail()
        } catch { XCTAssertEqual(error as? DeviceError, .invalidMetadata) }
        try session.logout()
        XCTAssertEqual(notifications, 1)
    }
}
