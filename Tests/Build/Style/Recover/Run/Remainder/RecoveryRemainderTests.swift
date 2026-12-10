import XCTest

@testable import kmap

final class RecoveryRemainderTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-remainder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testARegionIsWorthReadingForMoreCodesThanTheForecastIsOffBy() {
        let left = remainder([])
        XCTAssertTrue(left.isWorth(3))
        XCTAssertFalse(left.isWorth(2))
        XCTAssertEqual(left.unsettled, 5)
    }

    func testTheBestRegionMaySettleTheMostOfTheUnsureCodes() throws {
        let prefix = "test-\(UUID().uuidString.prefix(8))/"
        let all = try index(prefix: prefix)
        let left = remainder([
            tally(lon: 5, lat: 5, [0x100: 5]),
            tally(lon: 25, lat: 5, [0x100: 3, 0x200: 4, 0x300: 2]),
            tally(lon: 35, lat: 15, [0x400: 10])
        ])
        let first = try XCTUnwrap(best(left, in: all))
        XCTAssertEqual(first.region.id, prefix + "hills")
        XCTAssertEqual(first.codes, 2)
        // Without the hills: plain and big region may each settle 1 code, the big one with more
        // elements.
        let next = try XCTUnwrap(best(left, in: all, among: [prefix + "plain", prefix + "big"]))
        XCTAssertEqual(next.region.id, prefix + "big")
        XCTAssertEqual(next.codes, 1)
    }

    func testCountsAddUpOverARegionsSubdivisions() throws {
        let prefix = "test-\(UUID().uuidString.prefix(8))/"
        let left = remainder([
            tally(lon: 2, lat: 2, [0x100: 1]), tally(lon: 3, lat: 3, [0x100: 1]), tally(lon: 4, lat: 4, [0x100: 1])
        ])
        let first = try XCTUnwrap(best(left, in: try index(prefix: prefix)))
        XCTAssertEqual(first.region.id, prefix + "plain", "not the big region around it")
        XCTAssertEqual(first.codes, 1)
    }

    func testASubdivisionPast180CountsForTheRegionWestOfIt() throws {
        let json = """
            {"features": [{"properties": {"id": "zz-west", "name": "west",
              "urls": {"pbf": "https://example.org/west.osm.pbf"}},
             "geometry": {"coordinates": [[[-180, 0], [-170, 0], [-170, 10], [-180, 10]]]}}]}
            """
        let all = RegionIndex()
        try all.parse(Data(json.utf8))
        let slot = Evidence.slot(.point, 0x100)
        var left = RecoveryRemainder(codes: 100, never: 1)
        left.seen = [slot: RemainderSighting()]
        left.drawn = [
            SubdivisionTally(box: BBox(minLon: 179.9, minLat: 4, maxLon: 180.5, maxLat: 6), codes: [slot: 4])
        ]
        XCTAssertEqual(best(left, in: all)?.region.id, "zz-west")
    }

    func testTheBestRegionIsTheOneThatMaySettleTheMost() throws {
        let prefix = "test-\(UUID().uuidString.prefix(8))/"
        let all = try index(prefix: prefix)
        var left = RecoveryRemainder(codes: 100, tooFew: 2, mixed: 2)
        left.seen = [
            Evidence.slot(.point, 0x100): RemainderSighting(elements: 8, sources: 2, meant: 2),
            Evidence.slot(.point, 0x200): RemainderSighting(elements: 5000, sources: 900, meant: 900, mixed: true),
            Evidence.slot(.point, 0x300): RemainderSighting(elements: 30, sources: 30, meant: 1),
            Evidence.slot(.point, 0x400): RemainderSighting(elements: 2, sources: 1, meant: 1)
        ]
        // The plain draws 3 in plenty and may settle none; the hills draw 2 a little and may
        // settle both.
        left.drawn = [
            tally(lon: 5, lat: 5, [0x100: 3, 0x200: 9000, 0x300: 9000]),
            tally(lon: 25, lat: 5, [0x100: 4, 0x400: 4])
        ]
        let first = try XCTUnwrap(best(left, in: all))
        XCTAssertEqual(first.region.id, prefix + "hills")
        XCTAssertEqual(first.codes, 2)
        XCTAssertNil(best(left, in: all, among: [prefix + "plain"]))
    }

    func testGroundUnderAnExtractThatIsNoCandidateIsNotHandedOn() throws {
        let prefix = "test-\(UUID().uuidString.prefix(8))/"
        let all = try index(prefix: prefix)
        let left = remainder([tally(lon: 25, lat: 5, [0x100: 9])])
        XCTAssertNil(best(left, in: all, among: [prefix + "plain", prefix + "big"]))
    }

    func testNoRegionIsBestWhereNoneDrawsThemOftenEnough() throws {
        let all = try index(prefix: "test-\(UUID().uuidString.prefix(8))/")
        XCTAssertNil(best(remainder([]), in: all))
        XCTAssertNil(best(remainder([tally(lon: 5, lat: 5, [0x100: 2])]), in: all), "2 elements are no witness")
        XCTAssertNil(best(remainder([tally(lon: 100, lat: 50, [0x100: 9])]), in: all), "off every region")
    }

    func testTheRemainderCountsWhatTheRunDidNotLearn() throws {
        let detail: [FixtureSubdivision] = [
            .init(
                lon: 10.5,
                lat: 50.5,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [.init(type: 0x2a), .init(type: 0x2a), .init(type: 0x2b)]
            ),
            .init(
                lon: 12.5,
                lat: 50.5,
                halfLon: 0.2,
                halfLat: 0.2,
                points: [.init(type: 0x64), .init(type: 0x64), .init(type: 0x64), .init(type: 0x2f, sub: 0x01)]
            )
        ]
        let bounds = BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51)
        let img = try ImgFixture.container(
            [
                ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: detail)),
                ("63000001", "RGN", TreFixture.rgn(detail: detail))
            ],
            into: directory
        )
        func outcome(
            _ type: Int,
            _ status: CodeStatus,
            witnesses: Int,
            elements: Int
        ) -> CodeOutcome {
            CodeOutcome(
                kind: .point,
                type: type,
                witnesses: witnesses,
                elements: elements,
                unmatched: 0,
                ambiguous: 0,
                meaning: "",
                status: status,
                meant: witnesses
            )
        }
        // 0x2a00 seen once in 1 element, 0x2b00 settled, 0x7000 on 40 elements matching nothing,
        // 0x7100 on 9 with disagreeing witnesses; MiniRuleBook draws 0x2f01 already.
        let left = try RecoveryRemainder.read(
            of: img,
            off: [],
            outcomes: [
                "P2a00": outcome(0x2a00, .singleWitness, witnesses: 1, elements: 1),
                "P2b00": outcome(0x2b00, .resolved, witnesses: 9, elements: 9),
                "P7000": outcome(0x7000, .noEvidence, witnesses: 0, elements: 40),
                "P7100": outcome(0x7100, .mixed, witnesses: 9, elements: 9)
            ],
            rules: try MiniRuleBook.load(),
            stop: StopFlag()
        )
        XCTAssertEqual(left.codes, 6, "4 the run met, 2 drawn only off its ground")
        XCTAssertEqual(left.tooFew, 1)
        XCTAssertEqual(left.never, 2, "0x7000 and 0x6400, and not the default 0x2f01")
        XCTAssertEqual(left.mixed, 1)
        XCTAssertEqual(left.unsettled, 4)
        XCTAssertEqual(
            left.seen,
            [
                Evidence.slot(.point, 0x2a00): RemainderSighting(elements: 1, sources: 1, meant: 1),
                Evidence.slot(.point, 0x7000): RemainderSighting(elements: 40),
                Evidence.slot(.point, 0x7100): RemainderSighting(elements: 9, sources: 9, meant: 9, mixed: true),
                Evidence.slot(.point, 0x6400): RemainderSighting()
            ]
        )
        let drawn = left.drawn.sorted { $0.box.minLon < $1.box.minLon }
        XCTAssertEqual(drawn.map(\.codes), [[Evidence.slot(.point, 0x2a00): 2], [Evidence.slot(.point, 0x6400): 3]])
    }

    private func index(prefix: String) throws -> RegionIndex {
        func feature(_ id: String, _ box: [Double]) -> String {
            """
            {"properties": {"id": "\(prefix)\(id)", "name": "\(id)",
              "urls": {"pbf": "https://example.org/\(id).osm.pbf"}},
             "geometry": {"coordinates": [[[\(box[0]), \(box[1])], [\(box[2]), \(box[1])],
                                           [\(box[2]), \(box[3])], [\(box[0]), \(box[3])]]]}}
            """
        }
        let json = """
            {"features": [\(feature("plain", [0, 0, 10, 10])), \(feature("hills", [20, 0, 30, 10])),
                          \(feature("big", [0, 0, 40, 20]))]}
            """
        let out = RegionIndex()
        try out.parse(Data(json.utf8))
        return out
    }

    private func tally(lon: Double, lat: Double, _ codes: [Int: Int]) -> SubdivisionTally {
        SubdivisionTally(
            box: BBox(minLon: lon - 0.1, minLat: lat - 0.1, maxLon: lon + 0.1, maxLat: lat + 0.1),
            codes: Dictionary(uniqueKeysWithValues: codes.map { (Evidence.slot(.point, $0.key), $0.value) })
        )
    }

    /// 5 unsettled codes of 100; those of `drawn` never drawn on the ground read.
    private func remainder(_ drawn: [SubdivisionTally]) -> RecoveryRemainder {
        var out = RecoveryRemainder(codes: 100, tooFew: 2, never: 2, mixed: 1, drawn: drawn)
        for slot in drawn.flatMap(\.codes.keys) { out.seen[slot] = RemainderSighting() }
        return out
    }

    private func best(
        _ left: RecoveryRemainder,
        in index: RegionIndex,
        among ids: [String]? = nil
    ) -> (region: Region, codes: Int)? {
        let owners = GroundChoice.owners(in: index)
        return left.bestRegion(among: Set(ids ?? owners.map(\.id)), owners: owners)
    }
}
