import XCTest

@testable import kmap

final class FetchWatchTests: XCTestCase {
    func testTheLineEndsWithTheWork() async throws {
        let build = PipelineFixture.context(), done = Counter()
        build.board.set(.elevation, .running)
        let watch = FetchWatch(
            board: build.board,
            source: "Here",
            total: 4,
            flight: Flight(),
            report: build.board.report(.elevation)
        )
        await watch.during({ done.value }) {
            while build.board.detail(of: .elevation)?.hasPrefix("Here 0/4") != true { await Task.yield() }
            for _ in 0..<4 { done.increment() }
        }
        XCTAssertEqual(build.board.stages.first { $0.id == .elevation }?.fraction ?? 0, 1, accuracy: 1e-9)
        build.board.detail(.elevation, "over")
        try await Task.sleep(nanoseconds: FetchWatch.tick * 3 / 2)
        XCTAssertEqual(build.board.detail(of: .elevation), "over")
    }
}
