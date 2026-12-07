import XCTest

@testable import kmap

final class AbandonedDownloadsTests: XCTestCase {
    func testOldPartsOfDownloadsGoAndFreshOnesStay() throws {
        let build = PipelineFixture.context()
        Paths.ensure(Paths.pbfCache)
        let old = Paths.pbfCache.appendingPathComponent("old-region.osm.pbf.part1")
        let fresh = Paths.pbfCache.appendingPathComponent("new-region.osm.pbf.part1")
        try FileTools.write(Data("old".utf8), to: old)
        try FileTools.write(Data("new".utf8), to: fresh)
        addTeardownBlock {
            FileTools.removeIfPresent(old)
            FileTools.removeIfPresent(fresh)
        }
        try FileDates.setModified(old, to: Date().addingTimeInterval(-30 * .day))

        AbandonedDownloads(context: build).sweep()

        XCTAssertFalse(FileTools.exists(old))
        XCTAssertTrue(FileTools.exists(fresh))
        XCTAssertTrue(build.log.snapshot().map(\.text).contains { $0.hasPrefix("cleared") })
    }

    func testNothingToSweepSaysNothing() {
        let build = PipelineFixture.context()
        AbandonedDownloads(context: build).sweep()
        XCTAssertFalse(build.log.snapshot().map(\.text).contains { $0.hasPrefix("cleared") })
    }
}
