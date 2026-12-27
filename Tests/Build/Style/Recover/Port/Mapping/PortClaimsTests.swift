import XCTest

@testable import kmap

final class PortClaimsTests: PortTestCase {
    func testASharedNumberWearsTheFillThatCoversMoreGround() throws {
        let rules = try index(
            polygons: """
                landuse=farmland [0x1c resolution 20]
                landuse=grass [0x1c resolution 19]
                """
        )
        let evidence = ["landuse=farmland": ["A24": 200], "landuse=grass": ["A17": 900]]
        let byCount = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(
            byCount.first(where: { $0.ours == 0x1c })?.theirs,
            0x17,
            "with nothing but sightings the lawns win"
        )
        let byGround = PortMapping(
            codesByTag: evidence,
            theirExtents: [
                "landuse=farmland": ["A24": 5_000_000],
                "landuse=grass": ["A17": 300_000]
            ],
            rules: rules
        ).ported()
        XCTAssertEqual(byGround.first(where: { $0.ours == 0x1c })?.theirs, 0x24)
    }

    func testTheirOwnUseOfOurNumberSettlesIt() throws {
        let rules = try index(
            points: """
                tourism=museum [0x2c02 resolution 24]
                tourism=attraction & historic=* [0x2c02 resolution 24]
                tourism=attraction [0x2c0d resolution 24]
                """
        )
        let evidence = [
            "tourism=museum": ["P2c02": 100],
            "tourism=attraction": ["P6600": 300]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2c02 })?.theirs, 0x2c02)
    }

    /// 445 pitches are not painted as 13 sports centres.
    func testANamesakeDoesNotOutvoteAMeaningWithNoOtherNumber() throws {
        let rules = try index(
            polygons: """
                leisure=pitch [0x19 resolution 21]
                leisure=sports_centre [0x19 resolution 20]
                """
        )
        let evidence = [
            "leisure=sports_centre": ["A19": 13],
            "leisure=pitch": ["A41": 445]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x19 })?.theirs, 0x41)
        let housed = try index(
            polygons: """
                leisure=pitch [0x41 resolution 21]
                leisure=pitch & sport=* [0x19 resolution 21]
                leisure=sports_centre [0x19 resolution 20]
                """
        )
        XCTAssertEqual(
            PortMapping(codesByTag: evidence, rules: housed).ported().first(where: { $0.ours == 0x19 })?.theirs,
            0x19
        )
    }

    func testThePictureWithMostAtStakeTakesTheNumberFromTheNamesake() throws {
        let rules = try index(
            points: """
                tourism=museum [0x2c02 resolution 24]
                historic=ruins [0x2c02 resolution 24]
                tourism=attraction & historic=* [0x2c02 resolution 24]
                tourism=attraction [0x2c0d resolution 24]
                """
        )
        let evidence = [
            "tourism=museum": ["P2c02": 27],
            "historic=ruins": ["P661e": 31],
            "tourism=attraction": ["P6600": 240]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2c02 })?.theirs, 0x661e)
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2c0d })?.theirs, 0x6600)
    }

    /// 400 streams have their own number; 10 weirs have none, and 30 outweigh them.
    func testOnlyTheMeaningsWithNoOtherNumberAreAtStake() throws {
        let rules = try index(
            lines: """
                waterway=stream [0x18 resolution 22]
                waterway=stream & intermittent=yes [0x26 resolution 22]
                waterway=weir [0x26 resolution 22]
                waterway=canal [0x26 resolution 22]
                """
        )
        let evidence = [
            "waterway=canal": ["L26": 30],
            "waterway=stream": ["L18": 400],
            "waterway=weir": ["L18": 10]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x26 })?.theirs, 0x26)
        let more = evidence.merging(["waterway=weir": ["L18": 31]]) { $1 }
        XCTAssertEqual(
            PortMapping(codesByTag: more, rules: rules).ported().first(where: { $0.ours == 0x26 })?.theirs,
            0x18
        )
    }

    func testThePictureSeenMostWinsWhateverTheTagOrder() throws {
        let rules = try index(lines: "(railway=light_rail | railway=rail | railway=subway) [0x14 resolution 22]\n")
        let evidence = [
            "railway=light_rail": ["L12106": 6000],
            "railway=rail": ["L12103": 5000],
            "railway=subway": ["L12103": 3000]
        ]
        let rail = try XCTUnwrap(PortMapping(codesByTag: evidence, rules: rules).ported().first { $0.ours == 0x14 })
        XCTAssertEqual(rail.theirs, 0x12103)
        XCTAssertEqual(rail.witnesses, 8000)
        XCTAssertEqual(rail.meaning, "railway=rail")
    }
}
