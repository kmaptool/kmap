import XCTest

@testable import kmap

final class VenueScanTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-venues-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testABuildingInsideItsOwnSiteIsFoundInAFile() throws {
        let url = directory.appendingPathComponent("in.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        // The outer ring, then the inner one.
        writer.nodes([
            PBFNode(id: 1, lat: 44.0, lon: 33.0, tags: []),
            PBFNode(id: 2, lat: 44.0, lon: 33.01, tags: []),
            PBFNode(id: 3, lat: 44.01, lon: 33.01, tags: []),
            PBFNode(id: 4, lat: 44.01, lon: 33.0, tags: []),
            PBFNode(id: 5, lat: 44.002, lon: 33.002, tags: []),
            PBFNode(id: 6, lat: 44.002, lon: 33.004, tags: []),
            PBFNode(id: 7, lat: 44.004, lon: 33.004, tags: []),
            PBFNode(id: 8, lat: 44.004, lon: 33.002, tags: [])
        ])
        writer.ways([
            PBFWay(
                id: 100,
                refs: [1, 2, 3, 4, 1],
                tags: [("amenity", "school"), ("name", "Школа")]
            ),
            PBFWay(id: 200, refs: [5, 6, 7, 8, 5], tags: [("amenity", "school")])
        ])
        try writer.finish()

        let marked = try VenueScan(url: url).keepers().repeated
        XCTAssertEqual(marked, RepeatedVenues([.way(200)]))
    }

    func testAnExtractWithNothingToMarkMarksNothing() throws {
        let url = directory.appendingPathComponent("empty.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 44.0, lon: 33.0, tags: []),
            PBFNode(id: 2, lat: 44.0, lon: 33.01, tags: []),
            PBFNode(id: 3, lat: 44.01, lon: 33.01, tags: []),
            PBFNode(id: 4, lat: 44.01, lon: 33.0, tags: [])
        ])
        writer.ways([
            PBFWay(
                id: 100,
                refs: [1, 2, 3, 4, 1],
                tags: [("landuse", "meadow")]
            )
        ])
        try writer.finish()
        XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues())
    }

    /// Squares by their south-west corner and side, 4 nodes each from `10 * number`.
    private func write(
        _ name: String,
        _ squares: [(lon: Double, side: Double)],
        venues: [(lon: Double, tags: [(String, String)])] = [],
        ways: [(id: Int64, square: Int64, tags: [(String, String)])],
        relations: [PBFRelation]
    ) throws -> URL {
        func lon(_ east: Double) -> Double { east > 180 ? east - 360 : east }
        let url = directory.appendingPathComponent(name), writer = try PBFWriter(to: url)
        writer.header()
        let corners = [(0.0, 0.0), (0, 1), (1, 1), (1, 0)]
        for (number, square) in squares.enumerated() {
            let south = 44 - square.side / 2
            for (corner, at) in corners.enumerated() {
                let place = (lat: south + at.0 * square.side, lon: lon(square.lon + at.1 * square.side))
                writer.nodes([PBFNode(id: Int64(10 * number + corner), lat: place.lat, lon: place.lon, tags: [])])
            }
        }
        for (number, venue) in venues.enumerated() {
            writer.nodes([PBFNode(id: Int64(1000 + number), lat: 44, lon: lon(venue.lon), tags: venue.tags)])
        }
        for way in ways {
            let first = way.square * 10
            writer.ways([
                PBFWay(id: way.id, refs: [first, first + 1, first + 2, first + 3, first], tags: way.tags)
            ])
        }
        writer.relations(relations)
        try writer.finish()
        return url
    }

    private let school = [("amenity", "school")]

    /// The ways of the relation have no tags, and are in the file before it.
    func testASiteAndABuildingMayBeMultipolygons() throws {
        let multipolygon = PBFRelation(
            id: 5,
            members: [.init(kind: 1, ref: 2, role: "outer"), .init(kind: 1, ref: 3, role: "inner")],
            tags: [("type", "multipolygon")] + school
        )
        // A building with a yard on the ground of the school.
        let building = try write(
            "building",
            [(33, 0.01), (33.002, 0.004), (33.003, 0.001)],
            ways: [(1, 0, school), (2, 1, []), (3, 2, [])],
            relations: [multipolygon]
        )
        XCTAssertEqual(try VenueScan(url: building).keepers().repeated, RepeatedVenues([.relation(5)]))
        // Known by now, the file is read without the blobs of its nodes.
        XCTAssertEqual(try VenueScan(url: building).keepers().repeated, RepeatedVenues([.relation(5)]))
        // A ground with a hole, a building on it and a building in the hole.
        let ground = try write(
            "ground",
            [(33.004, 0.001), (33, 0.01), (33.006, 0.003), (33.007, 0.0005)],
            ways: [(1, 0, school), (2, 1, []), (3, 2, []), (4, 3, school)],
            relations: [multipolygon]
        )
        XCTAssertEqual(try VenueScan(url: ground).keepers().repeated, RepeatedVenues([.way(1)]))
    }

    /// The map has it off the ground of the school.
    func testOfARepeatedNodeTheLastCopyCounts() throws {
        let url = directory.appendingPathComponent("moved"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            [(0.0, 0.0), (0, 0.01), (0.01, 0.01), (0.01, 0)].enumerated().map {
                PBFNode(id: Int64($0), lat: 44 + $1.0, lon: 33 + $1.1, tags: [])
            }
                + [33.005, 33.5].map { PBFNode(id: 9, lat: 44.005, lon: $0, tags: school) }
        )
        writer.ways([PBFWay(id: 1, refs: [0, 1, 2, 3, 0], tags: school)])
        try writer.finish()
        XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues())
    }

    /// mkgmap takes the tags of the relation off the way: with the relation marked there is no POI.
    func testAMultipolygonDoesNotRepeatItsOwnOuterWay() throws {
        for (name, wayTags) in [("same", school), ("named", school + [("name", "No 1")])] {
            let url = try write(
                name,
                [(33, 0.01), (33.002, 0.004), (33.006, 0.001)],
                ways: [(1, 0, wayTags), (2, 1, []), (3, 2, school)],
                relations: [
                    PBFRelation(
                        id: 5,
                        members: [.init(kind: 1, ref: 1, role: "outer"), .init(kind: 1, ref: 2, role: "inner")],
                        tags: [("type", "multipolygon")] + school
                    )
                ]
            )
            XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues([.way(3)]), name)
        }
    }

    /// The way comes first.
    func testOf2AreasOf1SizeTheMultipolygonIsTheRepeat() throws {
        let url = try write(
            "equal",
            [(33, 0.01), (33, 0.01)],
            ways: [(1, 0, school), (2, 1, [])],
            relations: [
                PBFRelation(
                    id: 5,
                    members: [.init(kind: 1, ref: 2, role: "outer")],
                    tags: [("type", "multipolygon")] + school
                )
            ]
        )
        XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues([.relation(5)]))
    }

    func testARelationOfAnotherTypeIsNoVenue() throws {
        let site = PBFRelation(
            id: 5,
            members: [.init(kind: 1, ref: 2, role: "outer")],
            tags: [("type", "site")] + school
        )
        let url = try write(
            "site",
            [(33, 0.01), (33.002, 0.004)],
            ways: [(1, 0, school), (2, 1, [])],
            relations: [site]
        )
        XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues())
    }

    /// It is not round the earth, over a school of the same latitude far away.
    func testAnAreaAcross180CoversItsOwnGroundAlone() throws {
        let url = try write(
            "far",
            [(179.99, 0.02), (20, 0.004), (180.004, 0.002)],
            ways: [(1, 0, school), (2, 1, school), (3, 2, school)],
            relations: []
        )
        XCTAssertEqual(try VenueScan(url: url).keepers().repeated, RepeatedVenues([.way(3)]))
        for (lon, ways) in [(20.0, []), (180.005, [1])] as [(Double, Set<Int64>)] {
            let node = try write(
                "node",
                [(179.99, 0.02)],
                venues: [(lon, school)],
                ways: [(1, 0, school)],
                relations: []
            )
            XCTAssertEqual(try VenueScan(url: node).keepers().repeated.ways, ways)
        }
    }
}
