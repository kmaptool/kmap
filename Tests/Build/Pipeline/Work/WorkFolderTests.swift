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
        Paths.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: busy)))

        try WorkFolder(build).prepare()
        withExtendedLifetime(held) {}

        XCTAssertEqual(
            Set(FileTools.contents(of: work).map(\.lastPathComponent)),
            [own.lastPathComponent, "fresh", "kept", "users-own", "busy"]
        )
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: own.path), [KmapsWork.marker])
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

    /// Or empty, as cut short before its mark.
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

    /// A mkgmap project of the user's, named as the map.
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
        Paths.ensure(earlier.appendingPathComponent("tiles"))
        try Data().write(to: earlier.appendingPathComponent("tiles/areas.list"))
        Paths.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: earlier)))
        try WorkFolder(build).prepare()
        withExtendedLifetime(held) {}
        XCTAssertTrue(FileTools.exists(earlier))
    }

    /// Such a folder was the user's before kmap left a file there.
    func testAFolderWithAForeignFileAmongKmapsOwnIsLeftAlone() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()), folder = build.recipe.workDirectory
        Paths.ensure(folder.appendingPathComponent("tiles"))
        try Data().write(to: folder.appendingPathComponent("tiles/areas.list"))
        try Data("mine".utf8).write(to: folder.appendingPathComponent("notes.txt"))
        XCTAssertFalse(KmapsWork.isKmaps(folder))
        XCTAssertThrowsError(try WorkFolder(build).prepare())
        XCTAssertTrue(FileTools.exists(folder.appendingPathComponent("notes.txt")))
    }
}
