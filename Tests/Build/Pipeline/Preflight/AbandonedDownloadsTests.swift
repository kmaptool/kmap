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

    #if !os(Windows)
    /// The folder is the user's: only the parts of the pack go.
    func testThePartsOfAPackKeptElsewhereGoToo() throws {
        try XCTSkipIf(FileTools.exists(DataPack.sea.file), "there is a pack")
        let disk = try scratchFolder()
        let pack = disk.appendingPathComponent("my-sea.zip")
        let part = DataPackFetch.staging(for: pack).appendingPathExtension("part1")
        let other = disk.appendingPathComponent("film.part1")
        for file in [pack, part, other] {
            try FileTools.write("x", to: file)
            try FileDates.setModified(file, to: Date().addingTimeInterval(-30 * .day))
        }
        Paths.ensure(Paths.tools)
        try FileManager.default.createSymbolicLink(at: DataPack.sea.file, withDestinationURL: pack)
        addTeardownBlock { FileTools.removeIfPresent(DataPack.sea.file) }

        AbandonedDownloads(context: PipelineFixture.context()).sweep()

        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: disk.path).sorted(),
            ["film.part1", "my-sea.zip"]
        )
    }
    #endif

    func testWhatAKilledInstallLeftGoesToo() throws {
        let left = Paths.tools.appendingPathComponent("\(StagingSweep.java)test")
        Paths.ensure(left)
        addTeardownBlock { FileTools.removeIfPresent(left) }
        AbandonedDownloads(context: PipelineFixture.context()).sweep()
        XCTAssertFalse(FileTools.exists(left))
    }
}
