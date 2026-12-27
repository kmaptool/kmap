import XCTest

@testable import kmap

final class ClaimedBuildingsTests: XCTestCase {
    private static let claimants: Set<String> = ["amenity", "shop", "historic", "parking"]

    private let hall = ["amenity": "townhall", "building": "yes"]
    private let school = ["amenity": "school", "building": "school"]
    private let grounds = ["amenity": "townhall"]
    private let bakery = ["shop": "bakery", "building": "retail"]
    private let castle = ["historic": "castle", "building": "yes"]
    private let house = ["building": "yes"]

    /// Their map with a layer like ours: the claimant's area, and 1 code over every claimed
    /// building.
    private var layered: [String: CodeEvidence] {
        [
            "A23": code(0x23, [(1...40, hall), (41...60, grounds)]),
            "A8": code(0x08, [(101...150, bakery)]),
            "A36": code(0x36, [(1...40, hall), (101...150, bakery)]),
            "A13": code(0x13, [(201...900, house)])
        ]
    }

    func testABuildingIsClaimedByTheFirstKeyARuleDrawsBy() {
        let order = ClaimedBuildings.order(Self.claimants)
        XCTAssertEqual(order, ["amenity", "shop", "historic", "parking"], "meanings as they are read, then the rest")
        XCTAssertEqual(ClaimedBuildings.claimant(of: hall, among: order), "amenity=townhall")
        XCTAssertEqual(
            ClaimedBuildings.claimant(of: ["shop": "kiosk", "historic": "yes", "building": "yes"], among: order),
            "shop=kiosk"
        )
        XCTAssertEqual(
            ClaimedBuildings.claimant(of: ["parking": "multi-storey", "building": "yes"], among: order),
            "parking=multi-storey",
            "a key that is no meaning claims too"
        )
        XCTAssertNil(ClaimedBuildings.claimant(of: grounds, among: order), "no building")
        XCTAssertNil(ClaimedBuildings.claimant(of: house, among: order), "nothing claims it")
        XCTAssertNil(ClaimedBuildings.claimant(of: ["amenity": "cafe", "building": "no"], among: order))
        XCTAssertNil(ClaimedBuildings.claimant(of: ["tourism": "hotel", "building": "yes"], among: order))
    }

    func testTheCodeDrawingClaimedBuildingsWhateverClaimsThemIsTheLayer() {
        let found = layer(layered)
        XCTAssertEqual(found.code, "A36")
        XCTAssertEqual(found.drawn, 90)
        XCTAssertEqual(found.buildings, 90, "a source under 2 codes is 1 building")
    }

    func testTheirBuildingCodeIsTheLayerWhereTheyDrawTheBuildingFirst() {
        let found = layer([
            "A23": code(0x23, [(41...60, grounds)]),
            "A13": code(0x13, [(1...40, hall), (101...150, bakery), (201...900, house)])
        ])
        XCTAssertEqual(found.code, "A13")
    }

    func testAPictureThatChangesWithTheClaimantIsNoLayer() {
        let found = layer([
            "A23": code(0x23, [(1...40, hall), (41...60, grounds)]),
            "A8": code(0x08, [(101...150, bakery)]),
            "A13": code(0x13, [(201...900, house)])
        ])
        XCTAssertNil(found.code)
        XCTAssertEqual(found.buildings, 90)
    }

    func testClaimantsOfOneKeyShowNothing() {
        XCTAssertNil(layer(["A23": code(0x23, [(1...40, hall), (41...60, grounds)])]).code)
        // Even beside a real layer: the 2 codes draw the same buildings.
        XCTAssertNil(
            layer([
                "A23": code(0x23, [(1...40, hall), (301...320, school)]),
                "A36": code(0x36, [(1...40, hall), (301...320, school)])
            ]).code
        )
    }

    func testAClaimantTheCodeDoesNotDrawIsAVeto() {
        let found = layer([
            "Aa": code(0x0a, [(301...320, school)]),
            "A13": code(0x13, [(1...40, hall), (101...150, bakery), (201...900, house)])
        ])
        XCTAssertNil(found.code)
    }

    func testAClaimantSeenTooLittleHasNoSay() {
        var codes = layered
        codes["A22"] = code(0x22, [(401...402, castle)])
        XCTAssertEqual(layer(codes).code, "A36")
    }

    func testNoClaimantsNoAreasNoLayer() {
        let none = ClaimedBuildings.code(in: Array(Evidence(codes: layered).codes), claimedBy: [])
        XCTAssertNil(none.code)
        XCTAssertEqual(none.buildings, 0)
        var line = CodeEvidence(kind: .line, type: 0x36)
        for id in 1...40 { line.sources[Int64(id)] = hall }
        XCTAssertEqual(layer(["L36": line]).buildings, 0)
    }

    func testTheLedgerKeepsTheBuildingApartFromWhatClaimsIt() throws {
        var report = RecoveryReport()
        let found = try TagLedger.tally(Evidence(codes: layered), into: &report, claimedBy: Self.claimants)
        XCTAssertEqual(found.code, "A36")
        XCTAssertEqual(report.codesByTag[StylePort.claimedBuilding], ["A36": 90])
        XCTAssertEqual(report.extentByTag[StylePort.claimedBuilding]?["A36"], 900)
        XCTAssertEqual(report.codesByTag["amenity=townhall"], ["A23": 60])
        XCTAssertEqual(report.codesByTag["shop=bakery"], ["A8": 50])
        XCTAssertEqual(report.codesByTag["building=yes"], ["A13": 700])
        XCTAssertEqual(report.groundTags[StylePort.claimedBuilding], 90)
    }

    func testWithoutALayerEverySourceCountsForItsMeaning() throws {
        let evidence = Evidence(codes: [
            "A23": code(0x23, [(1...40, hall), (41...60, grounds)]),
            "A8": code(0x08, [(101...150, bakery)]),
            "A13": code(0x13, [(201...900, house)])
        ])
        var with = RecoveryReport(), without = RecoveryReport()
        try TagLedger.tally(evidence, into: &with, claimedBy: Self.claimants)
        try TagLedger.tally(evidence, into: &without)
        XCTAssertNil(with.codesByTag[StylePort.claimedBuilding])
        XCTAssertEqual(with.codesByTag, without.codesByTag)
        XCTAssertEqual(with.extentByTag, without.extentByTag)
        XCTAssertEqual(with.codesByTag["amenity=townhall"], ["A23": 60])
    }

    func testARaisedStopThrowsWithClaimantsToo() {
        let stop = StopFlag()
        stop.raise()
        var report = RecoveryReport()
        XCTAssertThrowsError(
            try TagLedger.tally(Evidence(codes: layered), into: &report, claimedBy: Self.claimants, stop: stop)
        ) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertTrue(report.codesByTag.isEmpty)
    }

    private func code(_ type: Int, _ groups: [(ids: ClosedRange<Int>, tags: [String: String])]) -> CodeEvidence {
        var code = CodeEvidence(kind: .area, type: type)
        for group in groups {
            for id in group.ids {
                code.add(Int64(id), tags: group.tags, SourceSighting(resolution: 24, extent: 10))
            }
        }
        return code
    }

    private func layer(_ codes: [String: CodeEvidence]) -> (code: String?, drawn: Int, buildings: Int) {
        ClaimedBuildings.code(in: Array(Evidence(codes: codes).codes), claimedBy: Self.claimants)
    }
}
