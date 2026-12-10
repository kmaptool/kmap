import XCTest

@testable import kmap

final class SilencedSheetTests: DeriveTestCase {
    func testARuleLeftOnANumberTheirMapMeansOtherwiseIsSilenced() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P2f01": forCode(
                    .point,
                    0x2f01,
                    seed: &seed,
                    [(["tourism": "information"], 60)]
                ),
                // 4 of 900 fuel stations claim nothing.
                "P2c01": forCode(
                    .point,
                    0x2c01,
                    seed: &seed,
                    [(["tourism": "hotel"], 2000), (["amenity": "fuel"], 4)]
                )
            ],
            ground: [
                "amenity=fuel": 900, "tourism=hotel": 2400,
                "tourism=information": 100
            ],
            typDefined: [.point: [0x2f01, 0x2c01]]
        )
        XCTAssertTrue(
            report.sheet.contains("silenced")
                && report.sheet.contains("- amenity=fuel [0x2f01 resolution 24]"),
            "their 0x2f01 is an information board, so our fuel rule draws nothing"
        )
    }

    func testARuleOnANumberTheirStyleNeverPaintsDrawsNothing() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P2c01": forCode(.point, 0x2c01, seed: &seed, [(["tourism": "hotel"], 90)])
            ],
            typDefined: [.point: [0x2c01]]
        )
        XCTAssertTrue(
            report.sheet.contains("- amenity=fuel [0x2f01 resolution 24]"),
            "their style paints no 0x2f01, so our fuel rule has no picture"
        )
    }

    func testAMapWithoutATypSilencesNothing() {
        var seed: Int64 = 0
        let report = derive([
            "P2c01": forCode(.point, 0x2c01, seed: &seed, [(["tourism": "hotel"], 90)])
        ])
        XCTAssertFalse(report.sheet.contains("silenced"))
    }

    func testARuleTheirTypWouldRepaintIsSilenced() {
        // Their TYP paints 0x1c, their map uses it for barracks, and no farmland was seen: the
        // farmland rule is deleted.
        var seed: Int64 = 0
        let report = derive(
            [
                "A1C": forCode(
                    .area,
                    0x1c,
                    seed: &seed,
                    [(["landuse": "military"], 10)]
                )
            ],
            typDefined: [.area: [0x1c]]
        )
        XCTAssertTrue(
            report.sheet.contains("- landuse=farmland [0x1c resolution 20]"),
            report.sheet
        )
        XCTAssertFalse(report.sheet.contains("+ landuse=farmland"), report.sheet)
    }

    func testNothingIsSilencedWithoutTheirTypDefiningTheCode() {
        // Without 0x1c in their TYP the receiver draws its own default, and the rule stays.
        var seed: Int64 = 0
        let report = derive([
            "A1C": forCode(
                .area,
                0x1c,
                seed: &seed,
                [(["landuse": "military"], 10)]
            )
        ])
        XCTAssertFalse(report.sheet.contains("- landuse=farmland"), report.sheet)
    }
}
