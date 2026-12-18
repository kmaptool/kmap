import XCTest

@testable import kmap

#if !os(Windows)
final class InterruptWatchTests: XCTestCase {
    private func isIgnored(_ number: Int32) -> Bool { disposition(number) == 1 }

    /// SIG_DFL is 0, SIG_IGN 1, a handler its address.
    private func disposition(_ number: Int32) -> Int {
        let previous = signal(number, SIG_IGN)
        signal(number, previous)
        return previous.map { unsafeBitCast($0, to: Int.self) } ?? 0
    }

    /// As under `nohup`.
    func testASignalTheCallerIgnoredIsLeftAlone() {
        let hangUp = signal(SIGHUP, SIG_IGN)
        // As a shell's background job would not leave them.
        let interrupt = signal(SIGINT, SIG_DFL), terminate = signal(SIGTERM, SIG_DFL)
        defer {
            signal(SIGHUP, hangUp)
            signal(SIGINT, interrupt)
            signal(SIGTERM, terminate)
        }
        let watch = InterruptWatch {}
        XCTAssertEqual(watch.sources.count, 2, "Ctrl+C and the polite kill only")
        watch.stop()
        XCTAssertTrue(isIgnored(SIGHUP))
        XCTAssertFalse(isIgnored(SIGINT), "put back as it was")
    }

    /// The program ends after it, and the default action would end it before its tools.
    func testAfterAStopTheSignalsStayIgnored() async throws {
        let terminate = signal(SIGTERM, SIG_DFL)
        defer { signal(SIGTERM, terminate) }
        let stopped = Locked(false)
        let watch = InterruptWatch { stopped.withLock { $0 = true } }
        #if os(Linux)
        // libdispatch puts in its handler at the 1st source of a signal in the process only, a
        // moment later. After a watch that put the default back, it hears nothing.
        let installed = Date().addingTimeInterval(1)
        while isIgnored(SIGTERM), Date() < installed { try await Task.sleep(nanoseconds: 10_000_000) }
        if isIgnored(SIGTERM) {
            watch.stop()
            throw XCTSkip("an earlier watch in this process: the gate runs each test alone")
        }
        #endif
        // Not Ctrl+C: a 2nd one, after the tests before, would end the process. To the process,
        // as a terminal sends it: a thread of the pool blocks signals on Linux.
        kill(getpid(), SIGTERM)
        let deadline = Date().addingTimeInterval(5)
        while !stopped.withLock({ $0 }), Date() < deadline { try await Task.sleep(nanoseconds: 1_000_000) }
        watch.stop()
        XCTAssertTrue(stopped.withLock { $0 })
        // Ignored, or on Linux the handler of libdispatch.
        XCTAssertNotEqual(disposition(SIGTERM), 0)
    }
}
#endif
