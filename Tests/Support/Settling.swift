import XCTest

@testable import kmap

@MainActor
func settles(within seconds: Double = 3, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while !condition() {
        if Date() > deadline { return false }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

/// `settles`, failing on the line of the caller.
@MainActor
func expectSettled(
    _ message: String = "",
    within seconds: Double = 3,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ condition: () -> Bool
) async {
    let held = await settles(within: seconds, condition)
    XCTAssertTrue(held, message, file: file, line: line)
}
