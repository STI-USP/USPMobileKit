import XCTest
@testable import OIDCSpike

@MainActor private final class Fake: Credentials {
    var current: String? = "initial"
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
            expired = false
            current = "new"
        }
        return current!
    }

    func save() throws {
        if storageFailure { throw SessionError.storage }
        saves += 1
    }

    func clear() { cleared = true }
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
