import XCTest

@testable import kmap

final class LowSpaceWarningTests: XCTestCase {
    /// A full volume cannot be made on demand.
    func testRoomEnoughSaysNothing() throws {
        let work = try scratchFolder()
        let build = PipelineFixture.context(workRoot: work)
        guard let free = FileTools.freeSpaceBytes(at: work), free > 8_000_000_000 else {
            throw XCTSkip("this volume is nearly full")
        }
        LowSpaceWarning(context: build).run()
        XCTAssertFalse(build.log.snapshot().map(\.text).contains { $0.contains("free on the volume") })
    }
}
