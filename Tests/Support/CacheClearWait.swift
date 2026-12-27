import XCTest

@testable import kmap

/// Checks that work on a cache begins only after a clear of it.
enum CacheClearWait {
    static func check(
        elevation: Bool,
        of work: @escaping @Sendable () async throws -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        Paths.ensure(Paths.locks)
        var clear = HeldLock(trying: CacheClearing.inUseLock(elevation: elevation))
        XCTAssertEqual(clear?.isHeld, true, file: file, line: line)
        let isDone = Locked(false)
        let waiting = Task {
            try? await work()
            isDone.withLock { $0 = true }
        }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertFalse(isDone.withLock { $0 }, "waits for the clear", file: file, line: line)
        clear = nil
        await waiting.value
    }
}
