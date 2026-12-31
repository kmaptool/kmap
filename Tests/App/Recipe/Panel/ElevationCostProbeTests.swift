import XCTest

@testable import kmap

@MainActor
final class ElevationCostProbeTests: ReliefTestCase {
    private let cells = ["N44E034", "N44E035", "N45E034", "N45E035"]

    private func answered(_ probe: ElevationCostProbe) async throws {
        while probe.isRunning { try await Task.sleep(nanoseconds: 1_000_000) }
    }

    /// With every cell in the cache no request is sent.
    func testTheFigureIsOfTheSourcesOnTheForm() async throws {
        for source in ["COP1", "COP3"] { try plant(source, cells) }
        let probe = ElevationCostProbe(), regions = context().recipe.regions
        probe.refresh(sources: "copernicus1", regions: regions)
        try await answered(probe)
        XCTAssertEqual(probe.estimates.map(\.source), ["copernicus1"])
        probe.refresh(sources: "copernicus3", regions: regions)
        XCTAssertTrue(probe.isRunning)
        probe.refresh(sources: "copernicus1", regions: regions)
        XCTAssertFalse(probe.isRunning, "known, and the other is not needed any more")
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(probe.estimates.map(\.source), ["copernicus1"])
    }

    /// As after a build.
    func testAForgottenFigureIsAskedForAgain() async throws {
        let probe = ElevationCostProbe(), regions = context().recipe.regions
        try plant("COP1", cells)
        probe.refresh(sources: "copernicus1", regions: regions)
        try await answered(probe)
        XCTAssertEqual(probe.estimates.map(\.held), [4])
        FileTools.removeIfPresent(CopernicusDEM.glo30.cachedTile(cell(44, 34)))
        probe.forget()
        XCTAssertFalse(probe.hasAnswered)
        probe.refresh(sources: "copernicus1", regions: regions)
        try await answered(probe)
        XCTAssertEqual(probe.estimates.map(\.held), [3])
    }

    /// The form refreshes at every tick.
    func testAnEstimateUnderWayIsNotBegunAnew() async throws {
        try plant("COP1", cells)
        let probe = ElevationCostProbe(), regions = context().recipe.regions
        let end = Date().addingTimeInterval(10)
        repeat {
            probe.refresh(sources: "copernicus1", regions: regions)
            await Task.yield()
        } while !probe.hasAnswered && Date() < end
        XCTAssertEqual(probe.estimates.map(\.held), [4])
    }

    func testAStoppedEstimateIsNotShown() async throws {
        try plant("COP1", cells)
        let probe = ElevationCostProbe()
        probe.refresh(sources: "copernicus1", regions: context().recipe.regions)
        probe.stop()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(probe.estimates, [])
    }

    func testABuildWithoutElevationCostsNothing() async throws {
        try plant("COP1", cells)
        let probe = ElevationCostProbe(), regions = context().recipe.regions
        probe.refresh(sources: "copernicus1", regions: regions)
        try await answered(probe)
        probe.refresh(sources: "", regions: regions)
        XCTAssertEqual(probe.estimates, [])
        XCTAssertFalse(probe.isRunning)
    }
}
