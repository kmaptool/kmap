import XCTest

@testable import kmap

final class RepairScanTests: PBFTestCase {
    private let stages = [
        "read the road network", "found the loose ends", "found the places without a common node",
        "waited for the elevation",
        "planned the repairs"
    ]

    private func extract() throws -> URL {
        try written(to: path()) { writer in
            writer.nodes([
                PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: []), PBFNode(id: 2, lat: 44.5, lon: 33.502, tags: []),
                PBFNode(id: 3, lat: 44.50002, lon: 33.501, tags: []), PBFNode(id: 4, lat: 44.502, lon: 33.501, tags: [])
            ])
            writer.ways([
                PBFWay(id: 10, refs: [1, 2], tags: [("highway", "track")]),
                PBFWay(id: 11, refs: [3, 4], tags: [("highway", "path")])
            ])
        }
        return path()
    }

    private func scan(_ url: URL, _ timings: ScanTimings, stopAfter stages: Int) throws -> RepairScanResult {
        try RepairScan(
            url: url,
            options: RepairScanOptions(radius: 5),
            timings: timings,
            idleness: Idleness(jobs: 1) { _ in },
            shouldStop: { timings.slowestFirst.count >= stages }
        )
        .run()
    }

    func testAStopIsSeenBetweenTheStages() throws {
        let url = try extract()
        for done in 1..<stages.count {
            let timings = ScanTimings()
            XCTAssertThrowsError(try scan(url, timings, stopAfter: done)) { XCTAssertTrue($0 is CancellationError) }
            let noted = Set(timings.slowestFirst.map { $0.what.trimmingCharacters(in: .whitespaces) })
            XCTAssertEqual(noted, Set(stages.prefix(done)))
        }
        XCTAssertEqual(try scan(url, ScanTimings(), stopAfter: .max).found, 1)
    }

    /// The end is near a road that it is joined with 20 m away.
    func testAnEndLeftAsMappedIsJudgedToo() throws {
        let metre = 1 / GroundMetres.perDegree
        try written(to: path()) { writer in
            writer.nodes(
                [(0.0, 0.0), (0, 20), (0, 200), (3, 10), (3, 20)].enumerated().map {
                    PBFNode(id: Int64($0 + 1), lat: $1.0 * metre, lon: 33 + $1.1 * metre, tags: [])
                }
            )
            writer.ways([
                PBFWay(id: 10, refs: [1, 2, 3], tags: [("highway", "track")]),
                PBFWay(id: 11, refs: [4, 5, 2], tags: [("highway", "path")])
            ])
        }
        let outline = RegionOutline(
            rings: [OutlineRing(isHole: false, points: [(32, -1), (34, -1), (34, 1), (32, 1), (32, -1)])]
        )
        for (outline, hasNext, judged) in [(outline, true, [4]), (nil, true, []), (outline, false, [])]
            as [(RegionOutline?, Bool, [Int64])]
        {
            var options = RepairScanOptions(radius: 5)
            options.outline = outline
            options.hasNext = hasNext
            let result = try RepairScan(
                url: path(),
                options: options,
                timings: ScanTimings(),
                idleness: Idleness(jobs: 1) { _ in }
            )
            .run()
            XCTAssertEqual(result.plan.changes.map(\.end), [])
            XCTAssertEqual(result.judged, judged)
        }
    }

    /// The region before is reported half a second after the scan has come to its elevation, the
    /// last step before the plan.
    func testTheWaitForTheRegionBeforeIsNotOfThePlan() throws {
        let timings = ScanTimings(), earlier = Gate<RegionRepairs>(), elevation = Gate<[URL]>()
        var options = RepairScanOptions(radius: 5)
        options.earlier = earlier
        options.terrain = .awaited(elevation)
        let idleness = Idleness(jobs: 1) { _ in
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { earlier.open(RegionRepairs()) }
            elevation.open([])
        }
        _ = try RepairScan(url: try extract(), options: options, timings: timings, idleness: idleness).run()
        let seconds = Dictionary(uniqueKeysWithValues: timings.slowestFirst.map { ($0.what, $0.seconds) })
        XCTAssertGreaterThan(seconds["  wait for the previous region"] ?? 0, 0.25)
        XCTAssertLessThan(seconds["  planned the repairs"] ?? 1, 0.25)
    }

    /// The road crosses the meridian. The fence and the other road are wholly past it.
    func testAFencePast180ShutsTheGapThere() throws {
        let metre = 1 / GroundMetres.perDegree, lat = -16.5
        for fenced in [false, true] {
            let past = [3 * metre, 0.0029, 1.5 * metre, 1.5 * metre].map { -179.9999 + $0 }
            let places = [
                (lat, 179.9999), (lat, -179.9999), (lat, past[0]), (lat, past[1]), (lat - 0.001, past[2]),
                (lat + 0.001, past[3])
            ]
            try written(to: path()) { writer in
                writer.nodes(places.enumerated().map { PBFNode(id: Int64($0 + 1), lat: $1.0, lon: $1.1, tags: []) })
                writer.ways(
                    [
                        PBFWay(id: 1, refs: [1, 2], tags: [("highway", "path")]),
                        PBFWay(id: 2, refs: [3, 4], tags: [("highway", "path")])
                    ] + (fenced ? [PBFWay(id: 3, refs: [5, 6], tags: [("barrier", "fence")])] : [])
                )
            }
            let plan = try scan(path(), ScanTimings(), stopAfter: .max).plan
            XCTAssertEqual(plan.merges.isEmpty, fenced)
            XCTAssertEqual(plan.moves.values.contains { !(-180...180).contains($0.lon) }, false)
        }
    }
}
