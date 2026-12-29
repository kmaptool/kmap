import XCTest

@testable import kmap

final class AbandonedDownloadsTests: XCTestCase {
    func testOldPartsOfDownloadsGoAndFreshOnesStay() throws {
        let build = PipelineFixture.context()
        Folders.ensure(Paths.pbfCache)
        let old = Paths.pbfCache.appendingPathComponent("old-region.osm.pbf.new.part1")
        let fresh = Paths.pbfCache.appendingPathComponent("new-region.osm.pbf.new.part1")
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

    func testAPersonsPartsStay() throws {
        let own = [
            StagingSweep.archive("OpenJDK25U.tar.gz", for: .java), DataPackFetch.staging(for: DataPack.sea.file),
            DataPack.sea.file, Paths.pbfCache.appendingPathComponent("a.osm.pbf.new")
        ]
        let theirs = [
            Paths.tools.appendingPathComponent("OpenJDK25U.tar.gz"),
            Paths.tools.appendingPathComponent("venv/\(StagingSweep.archive("a", for: .java).lastPathComponent)"),
            Paths.pbfCache.appendingPathComponent("a.osm.pbf")
        ]
        let parts = (own + theirs).map { PartFiles(destination: $0).part(1) }
        addTeardownBlock { for part in parts { FileTools.removeIfPresent(part) } }
        for part in parts {
            Folders.ensure(part.deletingLastPathComponent())
            try FileTools.write("x", to: part)
            try FileDates.setModified(part, to: Date().addingTimeInterval(-30 * .day))
        }
        AbandonedDownloads(context: PipelineFixture.context()).sweep()
        XCTAssertEqual(parts.map(FileTools.exists), own.map { _ in false } + theirs.map { _ in true })
    }

    /// Also where the map has all its tiles, and none lands.
    func testPartsOfTilesGoFromEachSource() throws {
        addTeardownBlock { FileTools.removeIfPresent(Paths.hgtCache) }
        let files = ["COP3/N44E034.hgt", "VIEW1/N44E034.hgt", "COP3/seams.txt"].map { name in
            ElevationPart(of: Paths.hgtCache.appendingPathComponent(name)).url
        }
        let archive = ViewfinderStaging.archive(in: Paths.hgtCache.appendingPathComponent("VIEW1"))
        for file in files + [archive] {
            Folders.ensure(file.deletingLastPathComponent())
            try FileTools.write("x", to: file)
            try FileDates.setModified(file, to: Date().addingTimeInterval(-.day))
        }
        AbandonedDownloads(context: PipelineFixture.context()).sweep()
        XCTAssertEqual((files + [archive]).filter(FileTools.exists), [])
    }

    /// Downloaded, and not checked to the end.
    func testAWholeDownloadGoesWithAge() throws {
        let extract = Paths.pbfCache.appendingPathComponent("left-region.osm.pbf")
        let cell = try XCTUnwrap(DegreeCell(name: "N44E034"))
        let files = [
            ExtractLanding.file(for: extract), DataPackFetch.staging(for: DataPack.bounds.target),
            CopernicusDEM.glo30.downloadedTif(cell).deletingPathExtension().appendingPathExtension(
                CacheNames.assembling
            )
        ]
        Folders.ensure(Paths.pbfCache)
        CacheStamp(size: 1, lastModified: nil, md5: nil).write(besides: extract)
        try FileTools.write("x", to: extract)
        try FileDates.setModified(extract, to: Date().addingTimeInterval(-300 * .day))
        addTeardownBlock {
            for file in files + [extract, CacheStamp.url(for: extract)] { FileTools.removeIfPresent(file) }
        }
        for (age, isLeft) in [(TimeInterval.day, true), (30 * .day, false)] {
            for file in files {
                try Folders.make(file.deletingLastPathComponent())
                try FileTools.write("x", to: file)
                try FileDates.setModified(file, to: Date().addingTimeInterval(-age))
            }
            AbandonedDownloads(context: PipelineFixture.context()).sweep()
            XCTAssertEqual(files.map(FileTools.exists), [isLeft, isLeft, isLeft])
            XCTAssertTrue(FileTools.exists(extract), "in place, however old")
        }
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
        Folders.ensure(Paths.tools)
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
        let left = StagingSweep.folder(StagingSweep.java)
        Folders.ensure(left)
        addTeardownBlock { FileTools.removeIfPresent(left) }
        AbandonedDownloads(context: PipelineFixture.context()).sweep()
        XCTAssertFalse(FileTools.exists(left))
    }
}
