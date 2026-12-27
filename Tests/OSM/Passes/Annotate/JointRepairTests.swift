import XCTest

@testable import kmap

/// 2 extracts with a border at 33 E. The ways across it are whole in both.
final class JointRepairTests: PBFTestCase {
    private let metre = 1 / GroundMetres.perDegree
    private let track: Int64 = 10

    /// Metres from 45 N 33 E, to the east and to the north.
    private func place(_ east: Double, _ north: Double) -> (lat: Double, lon: Double) {
        (45 + north * metre, 33 + east * metre / cos(45 * .pi / 180))
    }

    private func box(from west: Double, to east: Double) -> RegionOutline {
        let (a, b) = (place(west, -5000), place(east, 5000))
        return RegionOutline(rings: [
            OutlineRing(points: [(a.lon, a.lat), (b.lon, a.lat), (b.lon, b.lat), (a.lon, b.lat)])
        ])
    }

    /// A track across the border, and a path with its end 3 m short of it.
    private func write(_ url: URL, kerb: Bool, endAt east: Double) throws {
        let places = [
            (-200.0, 0.0), (300, 0), (east, 3), (-200, 200), (east - 30, 1.5), (east + 30, 1.5)
        ]
        try written(to: url) { writer in
            writer.nodes(
                places.enumerated().map {
                    let at = place($1.0, $1.1)
                    return PBFNode(id: Int64($0 + 1), lat: at.lat, lon: at.lon, tags: [])
                }
            )
            writer.ways(
                [
                    PBFWay(id: track, refs: [1, 2], tags: [("highway", "track")]),
                    PBFWay(id: 11, refs: [4, 3], tags: [("highway", "path")])
                ] + (kerb ? [PBFWay(id: 12, refs: [5, 6], tags: [("barrier", "kerb")])] : [])
            )
        }
    }

    private func repaired(
        _ outlines: [RegionOutline?],
        kerb: Bool = false,
        endAt east: Double = 20
    ) throws
        -> [CollectedElements]
    {
        try repaired(outlines) { try write($0, kerb: kerb, endAt: east) }
    }

    private func repaired(
        _ outlines: [RegionOutline?],
        of write: (URL) throws -> Void
    ) throws -> [CollectedElements] {
        let relay = RepairRelay(order: Array(outlines.indices))
        let passes = try outlines.indices.map { index -> AnnotatePass in
            let source = path("\(index).osm.pbf")
            try write(source)
            var pass = AnnotatePass(source: source, destination: path("\(index)-out.osm.pbf"))
            pass.repair = RepairScanOptions(
                radius: 5,
                bridgesObstacles: true,
                outline: outlines[index],
                earlier: relay.before(index),
                hasNext: relay.hasNext(index),
                inventedIDs: InventedIDs.slice(ofRegion: index)
            )
            return pass
        }
        var scans = try passes.enumerated().map { index, pass in
            let scan = try pass.scan { _ in }
            relay.finish(index, with: scan.repair.handedOn)
            return scan
        }
        let joint = JointRepair(scans.map(\.repair), changes: relay.all.changes)
        for index in scans.indices { scans[index].repair = joint.share(of: index) }
        return try zip(passes, scans).map { pass, scan in
            _ = try pass.write(scan) { _ in }
            return try read(pass.destination)
        }
    }

    private func assertAlike(_ files: [CollectedElements], _ what: String, line: UInt = #line) {
        let ways = files.map { file in
            Dictionary(file.ways.filter { $0.id < 1000 }.map { ($0.id, $0.refs) }) { first, _ in first }
        }
        let nodes = files.map { file in
            Dictionary(file.nodes.filter { $0.id < 1000 }.map { ($0.id, [$0.lat, $0.lon]) }) { first, _ in first }
        }
        XCTAssertEqual(ways[0], ways[1], what, line: line)
        XCTAssertEqual(nodes[0], nodes[1], what, line: line)
    }

    /// The outline has no tags of its own, and is planned in 1 region.
    func testTheOutlineOfAPlatformFollowsAMergeInBothCopies() throws {
        let files = try repaired([nil, nil]) { url in
            let places = [(-60.0, 0.0), (0, 0), (3, 0), (60, 0), (3, -9), (9, -9)]
            try written(to: url) { writer in
                writer.nodes(
                    places.enumerated().map {
                        let at = place($1.0, $1.1)
                        return PBFNode(id: Int64($0 + 1), lat: at.lat, lon: at.lon, tags: [])
                    }
                )
                writer.ways([
                    PBFWay(id: 10, refs: [1, 2], tags: [("highway", "path")]),
                    PBFWay(id: 11, refs: [3, 4], tags: [("highway", "path")]),
                    PBFWay(id: 12, refs: [3, 5, 6, 3], tags: [])
                ])
                writer.relations([
                    PBFRelation(
                        id: 1,
                        members: [PBFMember(kind: 1, ref: 12, role: "outer")],
                        tags: [("type", "multipolygon"), ("railway", "platform")]
                    )
                ])
            }
        }
        assertAlike(files, "outline")
        for file in files {
            let refs = Dictionary(uniqueKeysWithValues: file.ways.map { ($0.id, $0.refs) })
            let kept = try XCTUnwrap(refs[11]?.first)
            XCTAssertEqual(refs[10], [1, kept])
            XCTAssertEqual(refs[12], [kept, 5, 6, kept])
        }
    }

    func testBothCopiesOfAWayHaveTheRepairOfEitherRegion() throws {
        for (what, overlap, east) in [("cut", 0.0, 20.0), ("overlapping", 100, 20), ("the first region", 0, -20)] {
            let files = try repaired([box(from: -5000, to: overlap), box(from: -overlap, to: 5000)], endAt: east)
            assertAlike(files, what)
            XCTAssertEqual(files[0].ways.first { $0.id == track }?.refs, [1, 3, 2], what)
            XCTAssertEqual(files[0].nodes.first { $0.id == 3 }?.lat ?? 0, 45, accuracy: 1e-7, what)
        }
    }

    func testALinkIsMadeOnceAndReachesTheTrackInBothCopies() throws {
        let cut = [box(from: -5000, to: 0), box(from: 0, to: 5000)]
        let overlapping = [box(from: -5000, to: 100), box(from: -100, to: 5000)]
        for (what, outlines) in [("cut", cut), ("overlapping", overlapping), ("no outlines", [nil, nil])]
            as [(String, [RegionOutline?])]
        {
            let files = try repaired(outlines, kerb: true)
            assertAlike(files, what)
            let links = files.flatMap(\.ways).filter { InventedIDs.all.contains($0.id) }
            XCTAssertEqual(links.count, 1, what)
            let landing = try XCTUnwrap(links.first?.refs.last)
            XCTAssertEqual(files[0].ways.first { $0.id == track }?.refs, [1, landing, 2], what)
            XCTAssertEqual(files.flatMap(\.nodes).filter { $0.id == landing }.count, 1, what)
        }
    }

    func testWithoutOutlinesAnEndIsPutInOnce() throws {
        let files = try repaired([nil, nil])
        assertAlike(files, "no outlines")
        XCTAssertEqual(files[0].ways.first { $0.id == track }?.refs, [1, 3, 2])
    }

    // MARK: Changes by hand

    private func part(_ changes: [RepairChange]) -> RepairScanResult {
        var part = RepairScanResult()
        for change in changes {
            part.plan.apply(change)
            part.plan.record(change)
        }
        return part
    }

    private func merge(_ gone: Int64, into kept: Int64) -> RepairChange {
        var change = RepairChange(end: gone)
        change.merge = RepairMerge(gone: gone, kept: kept, isBarrier: false, ways: [])
        return change
    }

    func testChainsOfMergesLeadThroughBothRegions() {
        let joint = JointRepair(
            [RepairScanResult(), RepairScanResult()],
            changes: [merge(1, into: 2), merge(5, into: 6), merge(6, into: 7)]
        )
        for region in 0...1 { XCTAssertEqual(joint.share(of: region).plan.merges, [1: 2, 5: 7, 6: 7]) }
    }

    /// A multipolygon may be whole in 1 extract only.
    func testTheOutlinesOfEveryRegionFollowTheMerges() {
        var parts = [RepairScanResult(), RepairScanResult()]
        parts[0].plan.routeOutlines = [7]
        parts[1].plan.routeOutlines = [8]
        let joint = JointRepair(parts, changes: [])
        for region in 0...1 { XCTAssertEqual(joint.share(of: region).plan.routeOutlines, [7, 8]) }
    }

    /// Its end may be merged by the second region.
    func testALinkIsOnlyInTheExtractOfItsRegion() {
        var linked = RepairChange(end: 5)
        linked.bridge = RepairBridge(
            node: 900,
            lat: 45,
            lon: 33,
            end: 5,
            word: "kerb",
            height: 0,
            length: 3,
            middle: (45, 33)
        )
        let merged = merge(5, into: 6)
        let joint = JointRepair([part([linked]), part([merged])], changes: [linked, merged])
        XCTAssertEqual(joint.share(of: 0).plan.bridges.map(\.end), [6])
        XCTAssertTrue(joint.share(of: 1).plan.bridges.isEmpty)
    }

    func testTheNewEndOfALengthenedRoadIsOnlyInTheExtractOfItsRegion() {
        var lengthened = RepairChange(end: 5)
        lengthened.landing = (node: 900, lat: 45, lon: 33)
        let joint = JointRepair([part([]), part([lengthened])], changes: [lengthened])
        XCTAssertEqual((0...1).map { joint.share(of: $0).plan.landings.map(\.node) }, [[], [900]])
    }

    /// 2 roads that cross at the border, each with a node there. A turn is forbidden.
    func testACrossingWith2NodesIsJoinedWithItsRestriction() throws {
        let box = [box(from: -5000, to: 0), box(from: 0, to: 5000)]
        let files = try repaired(box) { url in
            try written(to: url) { writer in
                writer.nodes(
                    [(-200, 0), (0, 0), (200, 0), (0, -200), (0, 0), (0, 200)].enumerated().map {
                        let at = place($1.0, $1.1)
                        return PBFNode(id: Int64($0 + 1), lat: at.lat, lon: at.lon, tags: [])
                    }
                )
                writer.ways([
                    PBFWay(id: 10, refs: [1, 2, 3], tags: [("highway", "track")]),
                    PBFWay(id: 11, refs: [4, 5], tags: [("highway", "track")]),
                    PBFWay(id: 12, refs: [5, 6], tags: [("highway", "track")])
                ])
                let members = [
                    PBFMember(kind: OSMMemberKind.way.rawValue, ref: 11, role: "from"),
                    PBFMember(kind: OSMMemberKind.node.rawValue, ref: 5, role: "via"),
                    PBFMember(kind: OSMMemberKind.way.rawValue, ref: 12, role: "to")
                ]
                writer.relations([PBFRelation(id: 20, members: members, tags: [("type", "restriction")])])
            }
        }
        for file in files {
            XCTAssertEqual(file.ways.map(\.refs), [[1, 2, 3], [4, 2], [2, 6]])
            XCTAssertEqual(file.relations.first?.ids, [11, 2, 12])
        }
    }

    func testEachRegionTellsOfItsOwnCrossings() {
        var own = part([merge(5, into: 6)])
        own.plan.united = 1
        own.plan.crossed = 2
        let joint = JointRepair([part([]), own], changes: [merge(5, into: 6)])
        XCTAssertEqual((0...1).map { joint.share(of: $0).plan.united }, [0, 1])
        XCTAssertEqual((0...1).map { joint.share(of: $0).plan.crossed }, [0, 2])
    }

    /// The second region was planned first, and the first one moved its node on.
    func testTheLastPlannedRepairOfANodeStands() {
        func move(to lat: Double) -> RepairChange {
            var change = RepairChange(end: 5)
            change.move = (node: 5, lat: lat, lon: 33)
            return change
        }
        for (changes, lat) in [([move(to: 45), move(to: 46)], 46.0), ([move(to: 46), move(to: 45)], 45)] {
            let joint = JointRepair([RepairScanResult(), RepairScanResult()], changes: changes)
            XCTAssertEqual(joint.share(of: 0).plan.moves[5]?.lat, lat)
        }
    }
}
