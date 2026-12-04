import XCTest

@testable import kmap

final class BuildPipelineTests: XCTestCase {
    private func stage(
        _ id: BuildPipeline.StageID,
        _ status: BuildPipeline.StageStatus = .pending,
        fraction: Double? = nil
    ) -> BuildPipeline.Stage {
        var out = BuildPipeline.Stage(id: id)
        out.status = status
        out.fraction = fraction
        return out
    }

    private func share(_ ids: BuildPipeline.StageID...) -> Double {
        ids.reduce(0) { $0 + BuildPipeline.StageWeights.measured[$1] }
    }

    private func snapshot(_ stages: [BuildPipeline.Stage]) -> BuildPipeline.Snapshot {
        BuildPipeline.Snapshot(
            stages: stages,
            finished: false,
            failure: nil,
            cancelled: false,
            outputs: [],
            startedAt: Date(),
            finishedAt: nil
        )
    }

    func testTheBarOnlyEverMovesForwards() {
        var one = stage(.elevation, .running)
        one.advance(to: 0.4)
        XCTAssertEqual(one.fraction, 0.4)
        one.advance(to: 0.1)
        XCTAssertEqual(one.fraction, 0.4)
        one.advance(to: 0.75)
        XCTAssertEqual(one.fraction, 0.75)
    }

    func testItIsClampedToTheEndOfTheStage() {
        var one = stage(.split, .running)
        one.advance(to: 4)
        XCTAssertEqual(one.fraction, 1)
        one.advance(to: 9)
        XCTAssertEqual(one.fraction, 1)
    }

    func testAStageThatHasNotSaidAnythingYetShowsNoPercentage() {
        // 0 would read as stuck.
        XCTAssertNil(stage(.download, .running).fraction)
        var one = stage(.download, .running)
        one.advance(to: 0)
        XCTAssertEqual(one.fraction, 0)
    }

    func testEveryStageHasSomethingToCallItself() {
        for id in BuildPipeline.StageID.allCases {
            XCTAssertFalse(id.title.isEmpty, id.rawValue)
        }
        XCTAssertEqual(BuildPipeline.StageID.allCases.count, 8)
        XCTAssertEqual(
            BuildPipeline.StageID.allCases.map(\.rawValue),
            [
                "preflight", "dataUpdate", "download", "elevation", "elevationBuild",
                "split", "compile", "collect"
            ]
        )
    }

    func testNothingStartedIsNoProgressAndEverythingDoneIsAllOfIt() {
        XCTAssertEqual(snapshot(BuildPipeline.StageID.allCases.map { stage($0) }).overall, 0)
        XCTAssertEqual(
            snapshot(BuildPipeline.StageID.allCases.map { stage($0, .done) })
                .overall,
            1,
            accuracy: 1e-9
        )
    }

    private func build(_ statuses: [BuildPipeline.StageID: BuildPipeline.StageStatus]) -> [BuildPipeline.Stage] {
        BuildPipeline.StageID.allCases.map { stage($0, statuses[$0] ?? .pending) }
    }

    func testASkippedStageHasNoShareOfTheBar() {
        let done = BuildPipeline.StageID.allCases.map {
            stage($0, $0 == .download || $0 == .elevation ? .skipped : .done)
        }
        XCTAssertEqual(snapshot(done).overall, 1, accuracy: 1e-9)
        let started = build([.preflight: .done, .dataUpdate: .skipped, .download: .skipped, .elevation: .skipped])
        XCTAssertEqual(
            snapshot(started).overall,
            share(.preflight) / (1 - share(.dataUpdate, .download, .elevation)),
            accuracy: 1e-9
        )
    }

    func testTheBarNeverGoesBackwardsAsTheBuildWalksThroughIt() {
        var stages = BuildPipeline.StageID.allCases.map { stage($0) }
        var last = 0.0
        for (index, id) in BuildPipeline.StageID.allCases.enumerated() {
            for step in [0.0, 0.3, 0.6, 1.0] {
                stages[index] = stage(id, .running, fraction: step)
                let now = snapshot(stages).overall
                XCTAssertGreaterThanOrEqual(
                    now,
                    last - 1e-9,
                    "\(id.rawValue) at \(step): \(now) after \(last)"
                )
                last = now
            }
            stages[index] = stage(id, .done)
            let now = snapshot(stages).overall
            XCTAssertGreaterThanOrEqual(now, last - 1e-9, "\(id.rawValue) done")
            last = now
        }
        XCTAssertEqual(last, 1, accuracy: 1e-9)
    }

    func testARunningStageCountsOnlyWhatItHasMeasured() {
        var stages = BuildPipeline.StageID.allCases.map {
            stage($0, $0 == .compile ? .running : ($0 == .collect ? .pending : .done))
        }
        let before = 1 - share(.compile, .collect)
        XCTAssertEqual(snapshot(stages).overall, before, accuracy: 1e-9)
        stages[6] = stage(.compile, .running, fraction: 0.01)
        XCTAssertGreaterThan(snapshot(stages).overall, before, "the first measured step moves it")
    }

    func testTwoStagesCanBeRunningAtOnceWithoutConfusingTheBar() {
        var stages = BuildPipeline.StageID.allCases.map { stage($0) }
        stages[0] = stage(.preflight, .done)
        stages[1] = stage(.dataUpdate, .done)
        stages[2] = stage(.download, .done)
        stages[3] = stage(.elevation, .running, fraction: 0.5)
        stages[4] = stage(.elevationBuild, .running, fraction: 0.25)
        let both = snapshot(stages).overall
        let measured =
            share(.preflight, .dataUpdate, .download) + share(.elevation) * 0.5 + share(.elevationBuild) * 0.25
        XCTAssertEqual(both, measured, accuracy: 1e-9)

        stages[3] = stage(.elevation, .done)
        XCTAssertGreaterThan(snapshot(stages).overall, both)
    }

    func testElevationIsWorthItsFetchAndItsBuildTogether() {
        let fetched = snapshot(build([.elevation: .done])).overall
        let builtToo = snapshot(build([.elevation: .done, .elevationBuild: .done])).overall
        XCTAssertEqual(builtToo, share(.elevation, .elevationBuild), accuracy: 1e-9)
        XCTAssertGreaterThan(builtToo, fetched)
    }

    func testAFailedStageDoesNotCountTowardsProgress() {
        let stages = BuildPipeline.StageID.allCases.map {
            stage($0, $0 == .compile ? .failed : ($0 == .collect ? .pending : .done))
        }
        XCTAssertEqual(
            snapshot(stages).overall,
            share(.preflight, .dataUpdate, .download, .elevation, .elevationBuild, .split),
            accuracy: 1e-9
        )
    }

    /// Whatever another kmap moves into the cache meanwhile.
    func testABuildReadsTheExtractItStartedWith() throws {
        let build = PipelineFixture.pipeline(workRoot: try scratchFolder())
        let cache = try scratchFolder()
        let cached = cache.appendingPathComponent("region-a.osm.pbf")
        try FileTools.write(Data("old".utf8), to: cached)
        let pinned = try XCTUnwrap(build.pinning([cached]).first)
        XCTAssertNotEqual(pinned, cached)
        XCTAssertEqual(pinned.lastPathComponent, cached.lastPathComponent)

        let fresh = cache.appendingPathComponent("fresh")
        try FileTools.write(Data("new".utf8), to: fresh)
        try FileTools.replace(cached, with: fresh)
        XCTAssertEqual(try String(contentsOf: pinned, encoding: .utf8), "old")

        build.unpinExtracts()
        XCTAssertFalse(FileTools.exists(pinned))
        XCTAssertEqual(try String(contentsOf: cached, encoding: .utf8), "new")
    }

    func testANewFolderTakesTheEarlierOnesPlaceAndNothingIsLeftBeside() throws {
        let folder = try scratchFolder()
        let build = PipelineFixture.pipeline()
        let earlier = folder.appendingPathComponent("map.gmap", isDirectory: true)
        try FileManager.default.createDirectory(at: earlier, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: earlier.appendingPathComponent("only-in-old"))
        let fresh = folder.appendingPathComponent("fresh", isDirectory: true)
        try FileManager.default.createDirectory(at: fresh, withIntermediateDirectories: true)
        try Data("new".utf8).write(to: fresh.appendingPathComponent("only-in-new"))

        _ = try build.place([(fresh, earlier)])

        XCTAssertTrue(FileManager.default.fileExists(atPath: earlier.appendingPathComponent("only-in-new").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: earlier.appendingPathComponent("only-in-old").path))
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: folder.path),
            ["map.gmap"],
            "neither the new one's partial nor the earlier one set aside stays"
        )
    }

    func testANewOutputThatCannotBeWrittenLeavesTheEarlierOneWhole() throws {
        #if os(Windows)
        throw XCTSkip("a read-only folder still takes new files here")
        #else
        try XCTSkipIf(getuid() == 0, "root writes into a read-only folder")
        let folder = try scratchFolder()
        let build = PipelineFixture.pipeline()
        let output = folder.appendingPathComponent("out", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let earlier = output.appendingPathComponent("map.img")
        try Data("old".utf8).write(to: earlier)
        let fresh = folder.appendingPathComponent("fresh.img")
        try Data("new".utf8).write(to: fresh)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: output.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: output.path) }

        XCTAssertThrowsError(try build.place([(fresh, earlier)]))
        XCTAssertEqual(try Data(contentsOf: earlier), Data("old".utf8))
        XCTAssertEqual(try Data(contentsOf: fresh), Data("new".utf8), "the new map is not lost either")
        #endif
    }

    /// A receiver would show the new first part beside the old second.
    func testASetIsPutInWholeOrNotAtAll() throws {
        let folder = try scratchFolder()
        let build = PipelineFixture.pipeline()
        let first = folder.appendingPathComponent("p1.img")
        let second = folder.appendingPathComponent("p2.img")
        try Data("old 1".utf8).write(to: first)
        try Data("old 2".utf8).write(to: second)
        let fresh = folder.appendingPathComponent("fresh-1.img")
        try Data("new 1".utf8).write(to: fresh)
        let missing = folder.appendingPathComponent("never-made.img")

        XCTAssertThrowsError(try build.place([(fresh, first), (missing, second)]))

        XCTAssertEqual(try Data(contentsOf: first), Data("old 1".utf8))
        XCTAssertEqual(try Data(contentsOf: second), Data("old 2".utf8))
        XCTAssertEqual(try Data(contentsOf: fresh), Data("new 1".utf8), "the new part goes back")
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)),
            ["p1.img", "p2.img", "fresh-1.img"]
        )
    }
}
