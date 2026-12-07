import XCTest

@testable import kmap

final class StageTimingsTests: XCTestCase {
    func testAMomentIsNotWorthASummary() {
        XCTAssertEqual(StageTimings().lines(of: [stage(.split, 0.5)]), [])
    }

    func testEachStageHasItsShareAndItsPieces() async throws {
        let timings = StageTimings()
        for _ in 0..<2 {
            try await timings.measure(.split, "cut the tiles") { try await Task.sleep(nanoseconds: 60_000_000) }
        }
        await timings.measure(.split, "nothing to speak of") {}
        let lines = timings.lines(of: [stage(.preflight, 0), stage(.split, 1), stage(.compile, 3)])
        XCTAssertEqual(lines.count, 6, "\(lines)")
        XCTAssertTrue(lines[2].contains("25%"), lines[2])
        XCTAssertTrue(lines[3].contains("cut the tiles"), "a piece measured twice is 1 line")
        XCTAssertTrue(lines[4].contains("75%"), lines[4])
        XCTAssertTrue(lines[5].contains("4.0 s"), lines[5])
    }

    func testAPieceThatThrowsIsNotCounted() async {
        let timings = StageTimings()
        try? await timings.measure(.split, "cut the tiles") {
            try await Task.sleep(nanoseconds: 60_000_000)
            throw CancellationError()
        }
        XCTAssertFalse(timings.lines(of: [stage(.split, 2)]).contains { $0.contains("cut the tiles") })
    }

    func testAPieceMeasuredTwiceAddsUp() async throws {
        let timings = StageTimings()
        for _ in 0..<10 { try await timings.measure(.split, "cut") { try await Task.sleep(nanoseconds: 15_000_000) } }
        XCTAssertTrue(
            timings.lines(of: [stage(.split, 2)]).contains { $0.contains("cut") },
            "15 ms alone are not shown"
        )
    }

    private func stage(_ id: StageID, _ seconds: Double) -> BuildStage {
        var stage = BuildStage(id: id)
        stage.seconds = seconds
        stage.peakBytes = 1_000_000_000
        return stage
    }
}
