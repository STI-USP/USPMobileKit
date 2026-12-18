import XCTest
@testable import OIDCSpike

@MainActor private final class Fake: Credentials {
    var current: String? = "initial"
    var expiration: Date? = .distantFuture
    var nextExpiration: Date? = .distantFuture
    var revoked: [String] = []
    var revokeFailure = false
    var clearFailure = false

    func revoke() async throws {
        revoked.append(current!)
        if revokeFailure { throw RevocationError.notConfirmed }
    }

    var expired = false
    var failure: SessionError?
    var storageFailure = false
    var rotations = 0
    var saves = 0
    var cleared = false
    var suspend: (() async -> Void)?

    func fresh(force: Bool) async throws -> String {
        if let failure { throw failure }
        if expired || force {
            rotations += 1
            await suspend?()
            expiration = nextExpiration
            expired = false
            current = "new"
        }
        return current!
    }

    func save() throws {
        if storageFailure { throw SessionError.storage }
        saves += 1
    }

    func clear() throws {
        if clearFailure { throw SessionError.storage }
        cleared = true
    }
}

final class SessionTests: XCTestCase {
    @MainActor func testConcurrentExpiry() async throws {
        let fake = Fake()
        fake.expired = true
        fake.suspend = { await Task.yield() }
        let session = Session(fake)
        let reads = (0..<10).map { _ in
            Task { try await session.read { (Data($0.utf8), 200) } }
        }
        for read in reads {
            let data = try await read.value
            XCTAssertEqual(data, Data("new".utf8))
        }
        XCTAssertEqual(fake.rotations, 1)
    }

    @MainActor func testConcurrent401() async throws {
        let fake = Fake()
        let session = Session(fake)
        var waiting: [CheckedContinuation<Void, Never>] = []
        let reads = (0..<10).map { _ in
            Task {
                try await session.read { token in
                    if token == "initial" {
                        await withCheckedContinuation { continuation in
                            waiting.append(continuation)
                            if waiting.count == 10 { waiting.forEach { $0.resume() } }
                        }
                        return (Data(), 401)
                    }
                    return (Data(token.utf8), 200)
                }
            }
        }
        for read in reads {
            let data = try await read.value
            XCTAssertEqual(data, Data("new".utf8))
        }
        XCTAssertEqual(fake.rotations, 1)
    }

    @MainActor func testHTTPRetryBound() async {
        for status in [401, 403] {
            let fake = Fake()
            var sent: [String] = []
            do {
                _ = try await Session(fake).read {
                    sent.append($0)
                    return (Data(), status)
                }
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, .http(status)) }
            XCTAssertEqual(sent, status == 401 ? ["initial", "new"] : ["initial"])
        }
    }

    @MainActor func testRefreshFailures() async {
        for failure in [SessionError.invalidGrant, .unavailable, .storage] {
            let fake = Fake()
            fake.expired = true
            if failure == .storage { fake.storageFailure = true } else { fake.failure = failure }
            do {
                _ = try await Session(fake).read { _ in XCTFail(); return (Data(), 200) }
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, failure) }
            XCTAssertEqual(fake.cleared, failure != .unavailable)
        }
    }

    @MainActor func testLogoutWhileRefreshing() async {
        let fake = Fake()
        let session = Session(fake)
        fake.expired = true
        fake.suspend = { try? session.logout() }
        defer { fake.suspend = nil }
        do {
            _ = try await session.read { _ in XCTFail(); return (Data(), 200) }
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .signedOut) }
        XCTAssertTrue(fake.cleared)
        XCTAssertEqual(fake.saves, 0)
    }

    @MainActor func testDelayed401UsesReplacement() async throws {
        let fake = Fake()
        let session = Session(fake)
        let data = try await session.read { token in
            if token == "initial" {
                _ = try await session.read { (Data(), $0 == "initial" ? 401 : 200) }
                return (Data(), 401)
            }
            return (Data(token.utf8), 200)
        }
        XCTAssertEqual(data, Data("new".utf8))
        XCTAssertEqual(fake.rotations, 1)
    }
}

extension SessionTests {
    @MainActor func testExpirationBoundaryAndUnknownLifetime() async throws {
        let now = Date(timeIntervalSince1970: 1000)
        for date in [nil, now, now.addingTimeInterval(-1), now.addingTimeInterval(1)] {
            let fake = Fake()
            fake.expiration = date
            let session = Session(fake, now: { now })
            _ = try await session.read { _ in (Data(), 200) }
            XCTAssertEqual(fake.rotations, date == now.addingTimeInterval(1) ? 0 : 1)
        }
    }

    @MainActor func testRotationSavedBeforeRejectingMissingLifetime() async {
        let fake = Fake()
        fake.expiration = nil
        fake.nextExpiration = nil
        do {
            _ = try await Session(fake).read { _ in XCTFail(); return (Data(), 200) }
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .unavailable) }
        XCTAssertEqual(fake.saves, 1)
        XCTAssertFalse(fake.cleared)
    }

    @MainActor func testTransientFailureCanRetryButInvalidGrantCannot() async throws {
        let fake = Fake()
        let session = Session(fake)
        fake.expiration = nil
        fake.failure = .unavailable
        do {
            _ = try await session.read { _ in XCTFail(); return (Data(), 200) }
            XCTFail()
        } catch { XCTAssertEqual(error as? SessionError, .unavailable) }
        fake.failure = nil
        _ = try await session.read { _ in (Data(), 200) }
        fake.failure = .invalidGrant
        for expected in [SessionError.invalidGrant, .signedOut] {
            do {
                _ = try await session.read { _ in XCTFail(); return (Data(), 200) }
                XCTFail()
            } catch { XCTAssertEqual(error as? SessionError, expected) }
        }
        XCTAssertTrue(fake.cleared)
    }

    @MainActor func testRevocationWaitsForRotationAndDoesNotSaveIt() async throws {
        let fake = Fake()
        fake.expiration = nil
        let session = Session(fake)
        let started = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        fake.suspend = {
            started.continuation.finish()
            for await _ in release.stream {}
        }
        let read = Task { try await session.read { _ in XCTFail(); return (Data(), 200) } }
        for await _ in started.stream {}
        let finish = Task {
            while session.active { await Task.yield() }
            XCTAssertTrue(fake.cleared)
            release.continuation.finish()
        }
        try await session.revokeAndLogout()
        await finish.value
        do { _ = try await read.value; XCTFail() }
        catch { XCTAssertEqual(error as? SessionError, .signedOut) }
        XCTAssertEqual(fake.saves, 0)
        XCTAssertEqual(fake.revoked, ["new"])
    }

    @MainActor func testRevocationFailureEndsAccessAndDoesNotRepeat() async {
        for localFailure in [false, true] {
            let fake = Fake()
            fake.clearFailure = localFailure
            fake.revokeFailure = true
            let session = Session(fake)
            for expected in [localFailure ? RevocationError.localCleanupFailed : .notConfirmed, .noSession] {
                do { try await session.revokeAndLogout(); XCTFail() }
                catch { XCTAssertEqual(error as? RevocationError, expected) }
            }
            XCTAssertFalse(session.active)
            XCTAssertEqual(fake.cleared, !localFailure)
            XCTAssertEqual(fake.revoked.count, 1)
        }
    }
}
