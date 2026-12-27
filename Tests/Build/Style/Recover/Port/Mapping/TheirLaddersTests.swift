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
            extents: ["landuse=meadow": ["L52": 1.5], "landuse=grass": ["L52": 2.5]]
        )
        let rung = try XCTUnwrap(out["landuse=*"]?.first)
        XCTAssertEqual(out["landuse=*"]?.count, 1)
        XCTAssertEqual(rung.seen.count, 40)
        XCTAssertEqual(rung.seen.extent, 4, accuracy: 1e-9)
    }

    func testTheZoomsAreThoseTheyDrewItAt() throws {
        let out = ladders(
            ["highway=track": ["La": 10, "L7": 10]],
            ours: ["highway=track": [0x0a]],
            zooms: ["La": [20: 3, 23: 7]]
        )
        let rungs = try XCTUnwrap(out["highway=track"])
        XCTAssertEqual(rungs.first { $0.code == 0x0a }?.finest, 23)
        XCTAssertEqual(rungs.first { $0.code == 0x0a }?.coarsest, 20)
        XCTAssertEqual(rungs.first { $0.code == 0x07 }?.finest, GarminGrid.fullResolution)
    }

    func testEachCodeIsToldByWhatTheirTypShowsForIt() throws {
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
            ["highway=track": ["La": 10, "L11f14": 10, "L7": 10]],
            ours: ["highway=track": [0x0a]],
            typ: typ
        )
        let looks = try XCTUnwrap(out["highway=track"]).map { ($0.code, $0.look) }
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: looks),
            [0x0a: .blank, 0x11f14: .picture, 0x07: .device]
        )
    }

    private func ladders(
        _ codesByTag: [String: [String: Int]],
        ours: [String: Set<Int>] = [:],
        zooms: [String: [Int: Int]] = [:],
        typ: TypSource? = nil,
        extents: [String: [String: Double]] = [:]
    ) -> [String: [TheirRung]] {
        TheirLadders(theirZooms: zooms, theirTyp: typ)
            .byMeaning(codesByTag: codesByTag, extents: extents, ourCodes: [.line: ours])[.line] ?? [:]
    }

    private func codes(_ rungs: [TheirRung]?) -> Set<Int> { Set((rungs ?? []).map(\.code)) }
}
