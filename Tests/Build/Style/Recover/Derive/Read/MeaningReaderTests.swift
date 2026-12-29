import XCTest

@testable import kmap

final class MeaningReaderTests: DeriveTestCase {
    /// A border that is a suburb too is drawn as the suburb.
    func testAnObjectMeansTheTagThatARuleDraws() throws {
        try FileTools.write(
            "place=suburb & area!=no [0x02 resolution 18]\nbuilding=* & building!=no [0x13 resolution 24]\n",
            to: folder.appendingPathComponent("polygons")
        )
        var reader = MeaningReader(rules: DefaultRuleBookReader.book(from: folder), kind: .area)
        let suburb = ["boundary": "administrative", "place": "suburb"]
        for (tags, tag, code) in [
            (suburb, "place=suburb", "2"),
            // The rule does not hold.
            (suburb.merging(["area": "no"]) { $1 }, "boundary=administrative", nil),
            (["boundary": "administrative", "place": "city"], "boundary=administrative", nil),
            // Another rule of theirs may draw what stands in it.
            (["power": "substation", "building": "yes"], "power=substation", nil),
            (["building": "yes"], "building=yes", "13")
        ] as [([String: String], String, String?)] {
            let meaning = try XCTUnwrap(reader.meaning(of: tags))
            XCTAssertEqual(meaning.tag, tag)
            XCTAssertEqual(meaning.opened?.code, code, tag)
        }
        XCTAssertNil(reader.meaning(of: ["natural": "coastline", "place": "suburb"]))
        XCTAssertNil(reader.meaning(of: ["name": "A"]))
    }

    /// A point is found by a node, and mkgmap marks the points that it makes of ways.
    func testAPointIsNoneOfAWay() throws {
        for file in ["points", "lines"] {
            try FileTools.write(
                "railway=halt & mkgmap:line2poi=true [0x01]\nrailway=halt & mkgmap:numbers=true [0x02]\n",
                to: folder.appendingPathComponent(file)
            )
        }
        let rules = DefaultRuleBookReader.book(from: folder)
        for (kind, code) in [(ElementKind.point, "2"), (.line, "1")] {
            var reader = MeaningReader(rules: rules, kind: kind)
            XCTAssertEqual(reader.meaning(of: ["railway": "halt"])?.opened?.code, code)
        }
    }
}
