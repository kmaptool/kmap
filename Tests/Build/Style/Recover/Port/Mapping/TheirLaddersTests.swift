import XCTest

@testable import kmap

final class TheirLaddersTests: PortTestCase {
    func testAPictureSeenTooRarelyTakesNoRung() {
        let fewest = PortThresholds.fewestToPort
        let out = ladders(["highway=track": ["La": fewest, "L7": fewest - 1]], ours: ["highway=track": [0x0a]])
        XCTAssertEqual(codes(out["highway=track"]), [0x0a])
    }

    func testAFamilyGathersOnlyTheValuesOursNamesNoRuleFor() {
        let out = ladders(
            ["highway=track": ["La": 10], "highway=service": ["L7": 5], "highway=path": ["L16": 4]],
            ours: ["highway=path": [0x16]]
        )
        XCTAssertEqual(codes(out["highway=*"]), [0x0a, 0x07])
        XCTAssertEqual(codes(out["highway=path"]), [0x16])
    }

    func testTheSameCodeUnderAFamilyAddsUpItsCountAndArea() throws {
        let out = ladders(
            ["landuse=meadow": ["L52": 10], "landuse=grass": ["L52": 30]],
            areas: ["landuse=meadow": ["L52": 1.5], "landuse=grass": ["L52": 2.5]]
        )
        let rung = try XCTUnwrap(out["landuse=*"]?.first)
        XCTAssertEqual(out["landuse=*"]?.count, 1)
        XCTAssertEqual(rung.count, 40)
        XCTAssertEqual(rung.area, 4, accuracy: 1e-9)
    }

    func testTheFinestZoomIsTheClosestTheyDrewItAt() throws {
        let out = ladders(
            ["highway=track": ["La": 10, "L7": 10]],
            ours: ["highway=track": [0x0a]],
            zooms: ["La": [20: 3, 23: 7]]
        )
        let rungs = try XCTUnwrap(out["highway=track"])
        XCTAssertEqual(rungs.first { $0.code == 0x0a }?.finest, 23)
        XCTAssertEqual(rungs.first { $0.code == 0x07 }?.finest, GarminGrid.fullResolution)
    }

    func testACodeTheirTypHasNoSectionForTakesNoRung() {
        let typ = TypSource.parse(ladder)
        let out = ladders(["highway=track": ["L11f14": 10, "La": 10]], ours: ["highway=track": [0x0a]], typ: typ)
        XCTAssertEqual(codes(out["highway=track"]), [0x11f14])
    }

    func testABlankPictureIsTheLookOnlyWhereNothingElseShows() {
        let typ = TypSource.parse(
            ladder + """

                [_line]
                Type=0x0a
                Xpm="2 1 2 1"
                "a c none"
                "b c none"
                "ab"
                [end]
                """
        )
        let out = ladders(
            ["highway=track": ["La": 10, "L11f14": 10], "highway=path": ["La": 10]],
            ours: ["highway=track": [0x0a], "highway=path": [0x16]],
            typ: typ
        )
        XCTAssertEqual(codes(out["highway=track"]), [0x11f14])
        XCTAssertEqual(codes(out["highway=path"]), [0x0a])
    }

    private func ladders(
        _ codesByTag: [String: [String: Int]],
        ours: [String: Set<Int>] = [:],
        zooms: [String: [Int: Int]] = [:],
        typ: TypSource? = nil,
        areas: [String: [String: Double]] = [:]
    ) -> [String: [TheirRung]] {
        TheirLadders.of(
            codesByTag: codesByTag,
            ourCodes: [.line: ours],
            theirZooms: zooms,
            theirTyp: typ,
            theirAreas: areas
        )[.line] ?? [:]
    }

    private func codes(_ rungs: [TheirRung]?) -> Set<Int> { Set((rungs ?? []).map(\.code)) }
}
