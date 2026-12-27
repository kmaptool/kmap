import XCTest

@testable import kmap

#if !os(Windows)
final class CoastDataTests: XCTestCase {
    private let cell = DegreeCell(lat: 44, lon: 34), east = DegreeCell(lat: 44, lon: 35)
    private var folder = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws { folder = try scratchFolder() }

    /// The tile at 63 north has the north of both cells, from 44.297 deg.
    private let shared = CoastTile(north: 63, east: 49)

    func testACellWithNoLandIsSea() async throws {
        let sea = try await openSea([CoastTile(north: 40, east: 40): "land"])
        XCTAssertEqual(sea, [cell, east])
    }

    func testATileOfLandIsLandInEachOfItsCells() async throws {
        let sea = try await openSea([shared: "land"])
        XCTAssertEqual(sea, [])
    }

    /// The tile goes from 34.45 to 35.16 deg.
    func testAShoreIsLandOnlyWhereTheLandIs() async throws {
        let island = [(lat: 44.5, lon: 34.6), (44.6, 34.6), (44.6, 34.7)]
        let sea = try await openSea([shared: "a.osm.pbf"], files: ["a.osm.pbf": island])
        XCTAssertEqual(sea, [east])
    }

    func testAShoreThatIsNotThereLeavesNothingKnown() async throws {
        var said: [String] = []
        let sea = try await openSea([shared: "a.osm.pbf"]) { said.append($0) }
        XCTAssertNil(sea)
        XCTAssertEqual(said.count, 1)
        XCTAssertTrue(said.allSatisfy { $0.hasPrefix("sea.zip: ") })
    }

    func testWithoutTheDataNothingIsKnown() async throws {
        let sea = try await data { _ in }.openSea(among: [cell])
        XCTAssertNil(sea)
    }

    func testAStopIsNoAnswer() async throws {
        try CoastFixture.pack(at: folder.appendingPathComponent("sea.zip"), [:])
        let data = data { _ in }, cell = cell
        let coast = data
        let run = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await coast.openSea(among: [cell])
        }
        switch await run.result {
        case .success: XCTFail("went on after a stop")
        case .failure(let error): XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    private func openSea(
        _ grounds: [CoastTile: String],
        files: [String: [(lat: Double, lon: Double)]] = [:],
        log: @escaping (String) -> Void = { _ in }
    ) async throws -> Set<DegreeCell>? {
        try CoastFixture.pack(at: folder.appendingPathComponent("sea.zip"), grounds, files: files)
        let data = data(log), sea = try await data.openSea(among: [cell, east])
        XCTAssertFalse(FileTools.exists(data.folder))
        return sea
    }

    private func data(_ log: @escaping (String) -> Void) -> CoastData {
        let pack = DataPack(
            id: .sea,
            url: folder,
            file: folder.appendingPathComponent("sea.zip"),
            what: "",
            withoutIt: ""
        )
        let runner = PipelineFixture.context().control.makeRunner()
        return CoastData(pack: pack, runner: runner, folder: folder.appendingPathComponent("coast"), log: log)
    }
}
#endif
