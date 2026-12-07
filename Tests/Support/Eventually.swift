import XCTest

@testable import kmap

extension XCTestCase {
    /// Throws where `condition` does not hold in time, so a failure is not a hang.
    func eventually(
        _ what: String,
        within seconds: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("waited \(Int(seconds)) s for: \(what)", file: file, line: line)
                throw CancellationError()
            }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// The end of `task`, or a failure once `seconds` pass.
    func settled<T: Sendable, Failure: Error>(
        _ task: Task<T, Failure>,
        _ what: String,
        within seconds: TimeInterval = 30,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws -> Result<T, Failure> {
        let ended = Locked<Result<T, Failure>?>(nil)
        Task {
            let result = await task.result
            ended.withLock { $0 = result }
        }
        try await eventually(what, within: seconds, file: file, line: line) { ended.withLock { $0 != nil } }
        return ended.withLock { $0! }
    }
}
