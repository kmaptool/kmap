import XCTest

@testable import kmap

final class WorkFolderTests: XCTestCase {
    func testWorkLeftByEarlierBuildsIsClearedButNotWhatIsNotKmaps() throws {
        let work = try scratchFolder()
        let build = PipelineFixture.context(workRoot: work)
        let own = build.recipe.workDirectory
        try FileManager.default.createDirectory(
            at: own.appendingPathComponent("tiles"),
            withIntermediateDirectories: true
        )
        try Data(count: 10).write(to: own.appendingPathComponent("tiles/1.osm.pbf"))
        try Data().write(to: own.appendingPathComponent(KmapsWork.marker))
        let old = Date().addingTimeInterval(-4 * 86_400)
        func folder(_ name: String, marked: Bool, at date: Date) throws -> URL {
            let url = work.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data(count: 5).write(to: url.appendingPathComponent("tile.img"))
            if marked {
                let marker = url.appendingPathComponent(KmapsWork.marker)
                try Data().write(to: marker)
                try FileDates.setModified(marker, to: date)
            }
            try FileDates.setModified(url, to: date)
            return url
        }
        _ = try folder("gone", marked: true, at: old)
        _ = try folder("fresh", marked: true, at: Date())
        let kept = try folder("kept", marked: true, at: old)
        try Data().write(to: kept.appendingPathComponent(KmapsWork.keptMarker))
        _ = try folder("users-own", marked: false, at: old)
        let busy = try folder("busy", marked: true, at: old)
        Folders.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: busy)))

        try WorkFolder(build).prepare()
        withExtendedLifetime(held) {}

        XCTAssertEqual(
            Set(FolderListing.contents(of: work).map(\.lastPathComponent)),
            [own.lastPathComponent, "fresh", "kept", "users-own", "busy"]
        )
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: own.path), [KmapsWork.marker])
    }

    /// Its mark may be removed first, and the rest looks like the user's.
    func testTheRestOfARemovalCutShortIsClearedWithTheFilesKeptToo() throws {
        let work = try scratchFolder(), build = PipelineFixture.context(workRoot: work)
        build.settings.overrideForRun { $0.keepWorkFiles = true }
        let folder = work.appendingPathComponent("map"), other = work.appendingPathComponent("other")
        for url in [folder, other] {
            Folders.ensure(url)
            try FileTools.write("tile", to: url.appendingPathComponent("tile"))
        }
        let aside = try XCTUnwrap(WorkRemoval.setAside(folder))
        XCTAssertFalse(FileTools.exists(folder))
        XCTAssertTrue(FileTools.exists(aside.appendingPathComponent("tile")))
        try WorkFolder(build).prepare()
        XCTAssertFalse(FileTools.exists(aside))
        XCTAssertTrue(FileTools.exists(other.appendingPathComponent("tile")))
        XCTAssertGreaterThan(WorkRemoval.remove(other), 0)
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: work.path),
            [build.recipe.workDirectory.lastPathComponent]
        )
    }

    func testAnUnmarkedFolderThatIsKeptStays() throws {
        let work = try scratchFolder(), build = PipelineFixture.context(workRoot: work, regions: 3)
        let unmarked = work.appendingPathComponent(build.recipe.areaSlug)
        Folders.ensure(unmarked)
        for name in [KmapsWork.marker, KmapsWork.keptMarker] {
            try Data().write(to: unmarked.appendingPathComponent(name))
        }
        try WorkFolder(build).prepare()
        XCTAssertTrue(FileTools.exists(unmarked))
    }

    /// The files of the cache have a 2nd name in the work folders.
    func testOnlyWhatIsFreedIsSaid() throws {
        let work = try scratchFolder(), build = PipelineFixture.context(workRoot: work)
        let extract = try scratchFolder().appendingPathComponent("a.osm.pbf")
        try FileTools.write(Data(count: 5000), to: extract)
        for folder in [build.recipe.workDirectory, work.appendingPathComponent("other")] {
            Folders.ensure(folder)
            let marker = folder.appendingPathComponent(KmapsWork.marker)
            try Data().write(to: marker)
            try FileDates.setModified(marker, to: Date().addingTimeInterval(-4 * .day))
            try Data(count: 10).write(to: folder.appendingPathComponent("tile"))
            XCTAssertTrue(FileTools.hardLink(extract, at: folder.appendingPathComponent("pinned")))
        }
        try WorkFolder(build).prepare()
        XCTAssertEqual(
            build.log.snapshot().map(\.text).filter { $0.hasPrefix("cleared") },
            ["cleared \(Fmt.bytes(20)) of work files left by earlier builds"]
        )
        XCTAssertEqual(FileTools.size(of: extract), 5000)
    }

    func testTheEarlierUnmarkedFolderOfABigSetIsCleared() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder(), regions: 3)
        let earlier = build.recipe.workRoot.appendingPathComponent(build.recipe.areaSlug)
        XCTAssertNotEqual(build.recipe.areaSlug, build.recipe.slug)
        try FileManager.default.createDirectory(
            at: earlier.appendingPathComponent("tiles"),
            withIntermediateDirectories: true
        )
        try Data().write(to: earlier.appendingPathComponent("tiles/areas.list"))
        try WorkFolder(build).prepare()
        XCTAssertFalse(FileTools.exists(earlier))
    }

    func testAFolderOfTheUsersNamedAsTheWorkFolderIsLeftAlone() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        try FileManager.default.createDirectory(at: build.recipe.workDirectory, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: build.recipe.workDirectory.appendingPathComponent("notes.txt"))
        XCTAssertThrowsError(try WorkFolder(build).prepare())
        XCTAssertTrue(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("notes.txt")))
    }

    /// Or empty, if interrupted before the mark.
    func testAnUnmarkedFolderAsKmapLeavesItIsCleared() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        try FileManager.default.createDirectory(
            at: build.recipe.workDirectory.appendingPathComponent("tiles"),
            withIntermediateDirectories: true
        )
        try Data().write(to: build.recipe.workDirectory.appendingPathComponent("annotated.osm.pbf"))
        XCTAssertNoThrow(try WorkFolder(build).prepare())
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: build.recipe.workDirectory.path),
            [KmapsWork.marker]
        )
        let empty = PipelineFixture.context(workRoot: try scratchFolder())
        try FileManager.default.createDirectory(at: empty.recipe.workDirectory, withIntermediateDirectories: true)
        XCTAssertNoThrow(try WorkFolder(empty).prepare())
    }

    /// A mkgmap project of the user with the name of the map.
    func testAProjectWithOtherToolsContoursIsLeftAlone() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        for name in ["style", "typ", "contours"] {
            try FileManager.default.createDirectory(
                at: build.recipe.workDirectory.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        let phyghtmap = build.recipe.workDirectory.appendingPathComponent(
            "contours/lon10.00_11.00lat47.00_48.00_srtm1v3.0.osm.pbf"
        )
        try Data().write(to: phyghtmap)
        XCTAssertThrowsError(try WorkFolder(build).prepare())
        XCTAssertTrue(FileTools.exists(phyghtmap))
        try Data().write(
            to: build.recipe.workDirectory.appendingPathComponent("contours/contour0001.osm.pbf.1a2b3c4d.partial")
        )
        XCTAssertNoThrow(try WorkFolder(build).prepare(), "with kmap's own, cut short too, it is kmap's")
    }

    func testAFolderWithKmapsNamesButNothingKmapMadeIsLeftAlone() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        for name in ["tiles", "style"] {
            try FileManager.default.createDirectory(
                at: build.recipe.workDirectory.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        XCTAssertThrowsError(try WorkFolder(build).prepare())
        XCTAssertTrue(FileTools.exists(build.recipe.workDirectory.appendingPathComponent("tiles")))
    }

    func testAFailedBuildsWorkIsKeptWhereThatIsAsked() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()), folder = WorkFolder(build)
        let mark = build.recipe.workDirectory.appendingPathComponent(KmapsWork.keptMarker)
        build.settings.overrideForRun { $0.keepWorkFiles = false }
        XCTAssertFalse(folder.isMade)
        try folder.prepare()
        XCTAssertTrue(folder.isMade)
        folder.leave()
        XCTAssertFalse(FileTools.exists(mark))
        build.settings.overrideForRun { $0.keepWorkFiles = true }
        folder.leave()
        XCTAssertTrue(FileTools.exists(mark))
        folder.cleanUp()
        XCTAssertTrue(FileTools.exists(build.recipe.workDirectory))
        build.settings.overrideForRun { $0.keepWorkFiles = false }
        folder.cleanUp()
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory))
    }

    func testTheUnmarkedFolderOfARunningBuildStays() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder(), regions: 3)
        let earlier = build.recipe.workRoot.appendingPathComponent(build.recipe.areaSlug)
        Folders.ensure(earlier.appendingPathComponent("tiles"))
        try Data().write(to: earlier.appendingPathComponent("tiles/areas.list"))
        Folders.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: earlier)))
        try WorkFolder(build).prepare()
        withExtendedLifetime(held) {}
        XCTAssertTrue(FileTools.exists(earlier))
    }

    /// The target folder is the user's, whatever is in it.
    func testARootThatIsALinkIsNotKmapsOwn() throws {
        let folder = try scratchFolder(), root = folder.appendingPathComponent("work")
        let link = folder.appendingPathComponent("link")
        Folders.ensure(root)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)
        XCTAssertTrue(KmapsWork.isOwnRoot(root, own: root))
        XCTAssertTrue(KmapsWork.isOwnRoot(link, own: root))
        XCTAssertFalse(KmapsWork.isOwnRoot(link, own: link))
        XCTAssertFalse(KmapsWork.isOwnRoot(folder, own: root))
    }

    /// Such a folder was the user's before kmap left a file there.
    func testAFolderWithAForeignFileAmongKmapsOwnIsLeftAlone() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()), folder = build.recipe.workDirectory
        Folders.ensure(folder.appendingPathComponent("tiles"))
        try Data().write(to: folder.appendingPathComponent("tiles/areas.list"))
        try Data("mine".utf8).write(to: folder.appendingPathComponent("notes.txt"))
        XCTAssertFalse(KmapsWork.isKmaps(folder))
        XCTAssertThrowsError(try WorkFolder(build).prepare())
        XCTAssertTrue(FileTools.exists(folder.appendingPathComponent("notes.txt")))
    }
}
