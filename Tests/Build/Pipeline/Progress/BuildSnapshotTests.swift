import XCTest

@testable import kmap

final class BuildSnapshotTests: XCTestCase {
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
        // 0 would look stuck.
        XCTAssertNil(stage(.download, .running).fraction)
        var one = stage(.download, .running)
        one.advance(to: 0)
        XCTAssertEqual(one.fraction, 0)
    }

    func testNothingStartedIsNoProgressAndEverythingDoneIsAllOfIt() {
        XCTAssertEqual(snapshot(StageID.allCases.map { stage($0) }).overall, 0)
        XCTAssertEqual(
            snapshot(StageID.allCases.map { stage($0, .done) })
                .overall,
            1,
            accuracy: 1e-9
        )
    }

    func testASkippedStageHasNoShareOfTheBar() {
        let done = StageID.allCases.map {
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
        var stages = StageID.allCases.map { stage($0) }
        var last = 0.0
        for (index, id) in StageID.allCases.enumerated() {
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
        var stages = StageID.allCases.map {
            stage($0, $0 == .compile ? .running : ($0 == .collect ? .pending : .done))
        }
        let before = 1 - share(.compile, .collect)
        XCTAssertEqual(snapshot(stages).overall, before, accuracy: 1e-9)
        stages[6] = stage(.compile, .running, fraction: 0.01)
        XCTAssertGreaterThan(snapshot(stages).overall, before, "the first measured step moves it")
    }

    func testTwoStagesCanBeRunningAtOnceWithoutConfusingTheBar() {
        var stages = StageID.allCases.map { stage($0) }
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
        let stages = StageID.allCases.map {
            stage($0, $0 == .compile ? .failed : ($0 == .collect ? .pending : .done))
        }
        XCTAssertEqual(
            snapshot(stages).overall,
            share(.preflight, .dataUpdate, .download, .elevation, .elevationBuild, .split),
            accuracy: 1e-9
        )
    }

    func testOnlyAWholeBuildIsASuccess() {
        var snapshot = snapshot([])
        XCTAssertFalse(snapshot.isSuccess)
        snapshot.finished = true
        XCTAssertTrue(snapshot.isSuccess)
        snapshot.cancelled = true
        XCTAssertFalse(snapshot.isSuccess)
        snapshot.cancelled = false
        snapshot.failure = "no space"
        XCTAssertFalse(snapshot.isSuccess)
    }

    private func stage(
        _ id: StageID,
        _ status: StageStatus = .pending,
        fraction: Double? = nil
    ) -> BuildStage {
        var out = BuildStage(id: id)
        out.status = status
        out.fraction = fraction
        return out
    }

    private func share(_ ids: StageID...) -> Double {
        ids.reduce(0) { $0 + StageWeights.measured[$1] }
    }

    private func snapshot(_ stages: [BuildStage]) -> BuildSnapshot {
        BuildSnapshot(
            stages: stages,
            finished: false,
            failure: nil,
            cancelled: false,
            outputs: [],
            startedAt: Date(),
            finishedAt: nil
        )
    }

    private func build(_ statuses: [StageID: StageStatus]) -> [BuildStage] {
        StageID.allCases.map { stage($0, statuses[$0] ?? .pending) }
    }
}
