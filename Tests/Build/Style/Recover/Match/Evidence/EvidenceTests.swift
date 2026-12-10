import XCTest

@testable import kmap

final class EvidenceTests: XCTestCase {
    func testASlotNamesItsCode() {
        for (kind, type) in [(ElementKind.point, 0x2f01), (.line, 0x16), (.area, 0x10f1d)] {
            let code = Evidence.code(ofSlot: Evidence.slot(kind, type))
            XCTAssertEqual(code?.kind, kind)
            XCTAssertEqual(code?.type, type)
        }
        XCTAssertNil(Evidence.code(ofSlot: 7 << 32))
    }

    func testANameBeatsADoubt() {
        XCTAssertGreaterThan(EvidenceMatch.matched.rawValue, EvidenceMatch.ambiguous.rawValue)
        XCTAssertGreaterThan(EvidenceMatch.ambiguous.rawValue, EvidenceMatch.unmatched.rawValue)
    }

    func testTalliesFromTwoCoresAddUpToOne() {
        func part(
            _ kind: ElementKind,
            _ type: Int,
            elements: Int,
            unmatched: Int,
            sources: [Int64: [String: String]]
        ) -> CodeEvidence {
            var code = CodeEvidence(kind: kind, type: type)
            code.elements = elements
            code.unmatched = unmatched
            code.sources = sources
            return code
        }
        var whole = Evidence(codes: [
            "L10206": part(
                .line,
                0x10206,
                elements: 6,
                unmatched: 2,
                sources: [11: ["highway": "residential"]]
            )
        ])
        whole.merge(
            Evidence(codes: [
                "L10206": part(
                    .line,
                    0x10206,
                    elements: 4,
                    unmatched: 1,
                    sources: [
                        11: ["highway": "residential"],
                        12: ["highway": "service"]
                    ]
                ),
                "A52": part(
                    .area,
                    0x52,
                    elements: 3,
                    unmatched: 0,
                    sources: [13: ["landuse": "forest"]]
                )
            ])
        )
        XCTAssertEqual(whole.codes["L10206"]?.elements, 10)
        XCTAssertEqual(whole.codes["L10206"]?.unmatched, 3)
        XCTAssertEqual(whole.codes["L10206"]?.sources.count, 2, "way 11 was seen by both")
        XCTAssertEqual(whole.codes["A52"]?.elements, 3, "a code only one piece saw")
    }
}
