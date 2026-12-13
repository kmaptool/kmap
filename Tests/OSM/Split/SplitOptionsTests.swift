import XCTest

@testable import kmap

final class SplitOptionsTests: XCTestCase {
    private let area = TileArea(minLat: 0, minLon: 0, maxLat: 2048, maxLon: 4096)

    private func options(_ change: (inout SplitOptions) -> Void = { _ in }) -> SplitOptions {
        let file = URL(fileURLWithPath: "/in.osm.pbf")
        var made = SplitOptions(inputs: [file], outputDirectory: file, mapID: 1, maxNodes: 1000, description: "")
        change(&made)
        return made
    }

    private func refusal(_ change: (inout SplitOptions) -> Void) -> SplitTrouble? {
        do { try options(change).validate() } catch { return error as? SplitTrouble }
        return nil
    }

    func testTheNodesOfATileFollowTheFewestTilesWanted() {
        func nodes(_ total: Int, least: Int) -> Int {
            options {
                $0.leastTiles = least
                $0.leastNodesPerTile = 100
            }.nodesPerTile(of: total)
        }
        XCTAssertEqual(nodes(4000, least: 1), 1000)
        XCTAssertEqual(nodes(4001, least: 8), 501, "rounded up, or a tile more is cut")
        XCTAssertEqual(nodes(400, least: 8), 100, "not below the floor")
        XCTAssertEqual(nodes(400, least: .max), 100)
        XCTAssertEqual(nodes(40_000, least: 8), 1000, "never past the most a tile may hold")
    }

    func testWhatTheSplitCanDoIsAccepted() {
        XCTAssertNoThrow(try options().validate())
        XCTAssertNoThrow(try options { $0.areas = [area] }.validate())
        XCTAssertNoThrow(try options { $0.shapeOverlap = 0 }.validate())
        let offGrid = TileArea(minLat: 5, minLon: 5, maxLat: 3000, maxLon: 1000)
        XCTAssertNoThrow(try options { $0.areas = [offGrid] }.validate())
    }

    func testWhatItWouldTrapOnOrCutWronglyIsRefused() {
        XCTAssertEqual(refusal { $0.inputs = [] }, .noInputs)
        let file = URL(fileURLWithPath: "/in.osm.pbf")
        XCTAssertEqual(refusal { $0.inputs = .init(repeating: file, count: 16384) }, .tooManyInputs(16384))
        XCTAssertEqual(refusal { $0.maxNodes = 0 }, .noRoomForNodes)
        XCTAssertEqual(refusal { $0.mapID = 0 }, .noNumbers(from: 0))
        XCTAssertEqual(refusal { $0.mapID = .max }, .noNumbers(from: .max))
        XCTAssertEqual(
            refusal {
                $0.mapID = 99_999_999
                $0.areas = [area, area]
            },
            .noNumbers(from: 99_999_999),
            "the second tile has none"
        )
        XCTAssertEqual(refusal { $0.shapeOverlap = 2049 }, .overlapTooWide(2049))
        XCTAssertEqual(refusal { $0.shapeOverlap = -1 }, .overlapTooWide(-1))
        XCTAssertEqual(refusal { $0.areas = [] }, .noAreas)
        XCTAssertEqual(refusal { $0.areas = .init(repeating: area, count: 16384) }, .tooManyAreas(16384, most: 16383))
        XCTAssertEqual(
            refusal { $0.areas = [area, TileArea(minLat: 0, minLon: 0, maxLat: 0, maxLon: 2048)] },
            .noSuchGround(area: 2),
            "no ground"
        )
        XCTAssertEqual(
            refusal { areas in
                areas.areas = [(0, 4100), (4100, 4200), (4200, 8192)].map {
                    TileArea(minLat: 0, minLon: $0.0, maxLat: 2048, maxLon: $0.1)
                }
            },
            .tooThin(area: 2),
            "no cell of its own"
        )
    }

    func testAnAreaBeyondThePlanetIsRefused() {
        let half = MapUnits.halfCircle, top = Int32.max - 4095
        for area in [
            TileArea(minLat: top, minLon: top, maxLat: top + 2048, maxLon: top + 2048),
            TileArea(minLat: 0, minLon: .min, maxLat: 2048, maxLon: 0),
            TileArea(minLat: 0, minLon: half, maxLat: 2048, maxLon: half + 4096)
        ] {
            XCTAssertEqual(refusal { $0.areas = [area] }, .noSuchGround(area: 1))
        }
        XCTAssertNil(refusal { $0.areas = [TileArea(minLat: -half, minLon: -half, maxLat: half, maxLon: half)] })
    }

    /// The numbers of the tiles are known only with the areas.
    func testATileIsNotWrittenOverAnExtract() throws {
        let folder = try scratchFolder(), own = folder.appendingPathComponent("7.osm.pbf")
        try FileTools.write("extract", to: own)
        let link = folder.appendingPathComponent("link.osm.pbf")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: own)
        for input in [own, link] {
            let options = SplitOptions(
                inputs: [input],
                outputDirectory: folder,
                mapID: 5,
                maxNodes: 1000,
                description: ""
            )
            XCTAssertNoThrow(try options.validate())
            XCTAssertNoThrow(try options.check(tiles: 2), "5 and 6")
            XCTAssertThrowsError(try options.check(tiles: 3)) {
                XCTAssertEqual($0 as? SplitTrouble, .tileOverInput(input.lastPathComponent))
            }
        }
        let elsewhere = SplitOptions(
            inputs: [own],
            outputDirectory: folder.appendingPathComponent("out"),
            mapID: 7,
            maxNodes: 1000,
            description: ""
        )
        XCTAssertNoThrow(try elsewhere.check(tiles: 3))
    }

    /// The same file on a disk that ignores case.
    func testATileIsNotWrittenOverAnExtractInAnotherCase() throws {
        let folder = try scratchFolder(), own = folder.appendingPathComponent("7.OSM.PBF")
        try FileTools.write("extract", to: own)
        let folds = FileTools.exists(folder.appendingPathComponent("7.osm.pbf"))
        let options = SplitOptions(inputs: [own], outputDirectory: folder, mapID: 7, maxNodes: 1000, description: "")
        XCTAssertEqual((try? options.validate()) == nil, folds)
    }
}
