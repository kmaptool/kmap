import XCTest

@testable import kmap

final class RecoveryMatcherTests: XCTestCase {
    func testAnObjectInTwoExtractsIsCountedOnce() async throws {
        let first = try extract("a.osm.pbf", villages: [1, 2, 3])
        let second = try extract("b.osm.pbf", villages: [3, 4])
        var dump = ElementDump()
        dump.cells = [GarminGrid.cell(lat: 44.503, lon: 34.501)]
        dump.elements = [DumpedElement(kind: .line, type: 0x100, from: 0, count: 1)]
        dump.resolutions = [24]
        let matcher = RecoveryMatcher(
            dump: dump,
            coarse: ElementDump(),
            frame: BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45),
            several: true,
            log: Log(),
            progress: nil
        )
        try await matcher.read(first)
        try await matcher.read(second)
        XCTAssertEqual(matcher.groundTags["place=village"], 4)
        XCTAssertTrue(matcher.finish().codes.values.allSatisfy(\.sources.isEmpty), "no village is drawn")
    }

    func testTheObjectsLeftOutAreCountedOverTheExtracts() async throws {
        let rules = FileManager.default.temporaryDirectory
            .appendingPathComponent("matcher-rules-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: rules, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: rules) }
        try "place=* [0x0b00 resolution 20]\n"
            .write(to: rules.appendingPathComponent("points"), atomically: true, encoding: .utf8)
        var dump = ElementDump()
        dump.cells = [GarminGrid.cell(lat: 44.503, lon: 34.5)]
        dump.elements = [DumpedElement(kind: .point, type: 0x100, from: 0, count: 1)]
        dump.resolutions = [24]
        let matcher = RecoveryMatcher(
            dump: dump,
            coarse: ElementDump(),
            frame: BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45),
            several: true,
            numbers: ObjectNumbers(directory: rules),
            log: Log(),
            progress: nil
        )
        try await matcher.read(try extract("a.osm.pbf", villages: [1, 2, 3]))
        try await matcher.read(try extract("b.osm.pbf", villages: [3, 4]))
        let counts = try XCTUnwrap(matcher.ground[.point]).values.map { [$0.present.count, $0.absent.count] }
        XCTAssertEqual(counts, [[1, 3]])
    }

    /// The map has a point for each car park of a node, and for 1 of the 3 areas.
    func testAPointWithoutANodeIsThatOfTheAreaAroundIt() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("matcher-areas-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try FileTools.write("amenity=parking [0x2f0b resolution 24]\n", to: folder.appendingPathComponent("points"))
        let url = folder.appendingPathComponent("parks.osm.pbf"), parking = [("amenity", "parking")]
        let writer = try PBFWriter(to: url)
        writer.header()
        var nodes: [PBFNode] = []
        for area in 0..<3 {
            for (corner, at) in [(0.0, 0.0), (0.001, 0), (0.001, 0.001), (0, 0.001)].enumerated() {
                nodes.append(
                    PBFNode(
                        id: Int64(area * 4 + corner + 1),
                        lat: 44.5 + Double(area) * 0.01 + at.0,
                        lon: 34.5 + at.1,
                        tags: []
                    )
                )
            }
        }
        for node in 0..<3 {
            nodes.append(PBFNode(id: Int64(20 + node), lat: 44.7, lon: 34.5 + Double(node) * 0.01, tags: parking))
        }
        // Its point is its own, though it is inside the 3rd area.
        nodes.append(PBFNode(id: 23, lat: 44.5205, lon: 34.5005, tags: parking))
        // Where the map has nothing.
        let beyond = [(44.8, 34.5), (44.801, 34.5), (44.801, 34.501), (44.9, 34.5)].enumerated().map { at, place in
            PBFNode(id: Int64(30 + at), lat: place.0, lon: place.1, tags: at == 3 ? parking : [])
        }
        writer.nodes(nodes + beyond)
        writer.ways(
            (0..<3).map { area in
                let first = Int64(area * 4 + 1)
                return PBFWay(id: first, refs: [first, first + 1, first + 2, first + 3, first], tags: parking)
            } + [PBFWay(id: 30, refs: [30, 31, 32, 30], tags: parking)]
        )
        try writer.finish()
        for (drawn, points, isAbsent) in [
            (4, [44.5005], true), (4, [44.5005, 44.5105], false), (4, [44.5005, 44.5105, 44.5207], false),
            (0, [44.5005], false)
        ] {
            let places = nodes.suffix(drawn).map { ($0.lat, $0.lon) } + points.map { ($0, 34.5005) }
            var dump = ElementDump()
            dump.cells = places.map { GarminGrid.cell(lat: $0.0, lon: $0.1) }
            dump.elements = places.indices.map { DumpedElement(kind: .point, type: 0x2f0b, from: Int32($0), count: 1) }
            // Of other things: the map covers the place.
            dump.elements.append(DumpedElement(kind: .point, type: 0x100, from: Int32(places.count), count: 1))
            dump.cells.append(GarminGrid.cell(lat: 44.702, lon: 34.502))
            dump.resolutions = dump.elements.map { _ in 24 }
            let matcher = RecoveryMatcher(
                dump: dump,
                coarse: ElementDump(),
                frame: BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45),
                several: false,
                numbers: ObjectNumbers(directory: folder),
                log: Log(),
                progress: nil
            )
            try await matcher.read(url)
            _ = matcher.finish()
            let count = matcher.areaPoints.areas["amenity=parking"]?.count(nil).told
            XCTAssertEqual(matcher.areaPoints.drawn, drawn == 0 ? [] : ["amenity=parking"])
            XCTAssertEqual(count?.areas, drawn == 0 ? 2 : 3, "the 3rd is off the ground of the map")
            XCTAssertEqual(count?.pointed, points.count)
            let alone = matcher.areaPoints.areas["amenity=parking"]?.count(nil, isAlone: true).told
            XCTAssertEqual(alone?.pointed, min(points.count, 2), "the 3rd has the node")
            if drawn > 0 { XCTAssertEqual(matcher.groundTags["amenity=parking"], 7) }
            XCTAssertEqual(
                matcher.areaPoints.absent { _ in [0x2f0b] }.map(\.tag),
                isAbsent ? ["amenity=parking"] : []
            )
        }
    }

    func testALineOnAWaysVerticesIsMatchedToTheWay() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("matcher-line-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("path.osm.pbf")
        var spots: [(id: Int64, lat: Double, lon: Double)] = []
        for n in 1...6 { spots.append((Int64(n), 44.5 + Double(n) * 0.001, 34.5 + Double(n) * 0.0007)) }
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(spots.map { PBFNode(id: $0.id, lat: $0.lat, lon: $0.lon, tags: []) })
        writer.ways([PBFWay(id: 10, refs: spots.map { $0.id }, tags: [("highway", "path")])])
        try writer.finish()

        var dump = ElementDump()
        dump.cells = spots.map { GarminGrid.cell(lat: $0.lat, lon: $0.lon) }
        dump.elements = [DumpedElement(kind: .line, type: 0x30, from: 0, count: Int32(spots.count))]
        dump.resolutions = [24]
        var coarse = ElementDump()
        coarse.resolutions = [22, 20]
        let matcher = RecoveryMatcher(
            dump: dump,
            coarse: coarse,
            frame: BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45),
            several: false,
            log: Log(),
            progress: nil
        )
        try await matcher.read(url)
        let evidence = matcher.finish()
        XCTAssertEqual(evidence.codes["L30"]?.sources[10]?["highway"], "path")
        XCTAssertEqual(evidence.codes["L30"]?.elements, 1)
        XCTAssertEqual([evidence.levels.closest, evidence.levels.all], [ZoomSet([24]), ZoomSet([20, 22, 24])])
    }

    private func extract(_ name: String, villages: [Int64]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("matcher-run-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(name)
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            villages.map {
                PBFNode(id: $0, lat: 44.5 + Double($0) * 0.001, lon: 34.5, tags: [("place", "village")])
            }
        )
        try writer.finish()
        return url
    }
}
