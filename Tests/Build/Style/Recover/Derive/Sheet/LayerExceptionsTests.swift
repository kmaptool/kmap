import XCTest

@testable import kmap

/// The number of the buildings lies over the grounds of shops too.
final class LayerExceptionsTests: DeriveTestCase {
    private let layer = "building=* [0x13 resolution 24 continue]"

    private func added(
        _ layered: [([String: String], Int)],
        otherwise: [([String: String], Int)],
        both: [([String: String], Int)] = [],
        rule: String? = nil,
        to sheet: [String] = []
    ) throws -> [String] {
        try FileTools.write((rule ?? layer) + "\n", to: folder.appendingPathComponent("polygons"))
        let rules = DefaultRuleBookReader.book(from: folder)
        func objects(_ kinds: [([String: String], Int)], from first: Int64) -> [Int64: [String: String]] {
            var id = first
            return kinds.reduce(into: [:]) { sources, kind in
                for _ in 0..<kind.1 {
                    sources[id] = kind.0.merging(["building": "yes"]) { $1 }
                    id += 1
                }
            }
        }
        let shared = objects(both, from: 9000)
        let codes = [(0x13, objects(layered, from: 1)), (0x2e, objects(otherwise, from: 1000))].map { type, sources in
            var code = CodeEvidence(kind: .area, type: type)
            code.sources = sources.merging(shared) { $1 }
            return code
        }
        var report = RecoveryReport()
        let evidence = Evidence(
            codes: Dictionary(uniqueKeysWithValues: codes.map { (Evidence.key(.area, $0.type), $0) })
        )
        let readings = try CodeReader(rules: rules, levels: evidence.levels, stop: StopFlag()).read(
            evidence,
            into: &report
        )
        return LayerExceptions(
            rules: rules,
            readings: Dictionary(uniqueKeysWithValues: readings.map { ($0.key, $0) })
        ).added(to: sheet)
    }

    func testAKindThatIsDrawnWithoutTheLayerIsLeftOutOfIt() throws {
        let offices = (["office": "yes"], 5), cafes = (["amenity": "cafe"], 9), banks = (["amenity": "bank"], 4)
        let sheet = try added([offices, banks], otherwise: [cafes])
        XCTAssertEqual(
            sheet,
            ["@@ polygons", "- " + layer, "+ building=* & amenity!=cafe [0x13 resolution 24 continue]"]
        )
        XCTAssertEqual(try added([offices, (["amenity": "cafe"], 9)], otherwise: [cafes]), [], "as many have it")
        XCTAssertEqual(try added([offices], otherwise: [(["amenity": "cafe"], 2)]), [], "too few")
        XCTAssertEqual(try added([(["office": "yes"], 2)], otherwise: [cafes]), [], "nothing tells of a layer")
        XCTAssertEqual(try added([offices], otherwise: [], both: [cafes]), [], "with the layer too")
        XCTAssertEqual(try added([offices], otherwise: [([:], 9)]), [], "nothing but what the layer is of")
        let few = [(["amenity": "cafe"], 2)], most = [(["amenity": "cafe"], 5)]
        XCTAssertEqual(try added([offices], otherwise: few, both: most), [], "most with the layer too")
    }

    func testAFamilyWithoutTheLayerIsLeftOutWhole() throws {
        let offices = (["office": "yes"], 5)
        let shops = ["toys", "books", "tea"].map { (["shop": $0], 4) }
        XCTAssertEqual(
            try added([offices], otherwise: shops).last,
            "+ building=* & shop!=* [0x13 resolution 24 continue]"
        )
        XCTAssertEqual(
            try added([offices], otherwise: Array(shops.prefix(2))).last,
            "+ building=* & shop!=books & shop!=toys [0x13 resolution 24 continue]"
        )
        XCTAssertEqual(
            try added([offices, (["shop": "ice"], 4)], otherwise: shops).last,
            "+ building=* & shop!=books & shop!=tea & shop!=toys [0x13 resolution 24 continue]"
        )
    }

    func testTheRareKindsOfAFamilyAreJudgedTogether() throws {
        let offices = (["office": "yes"], 5), shops = ["toys", "books", "tea"].map { (["shop": $0], 4) }
        func rare(_ count: Int) -> [([String: String], Int)] { (0..<count).map { (["shop": "s\($0)"], 1) } }
        XCTAssertEqual(
            try added([offices, (["shop": "ice"], 2)], otherwise: shops + rare(2)).last,
            "+ building=* & shop!=* [0x13 resolution 24 continue]"
        )
        XCTAssertEqual(
            try added([offices, (["shop": "ice"], 2)], otherwise: shops + rare(1)).last,
            "+ building=* & shop!=books & shop!=tea & shop!=toys [0x13 resolution 24 continue]"
        )
    }

    func testTheKindsAreLeftOutOfAnyLayer() throws {
        let layer = "building=yes | building=house [0x13 resolution 24 continue]"
        XCTAssertEqual(
            try added([(["office": "yes"], 5)], otherwise: [(["amenity": "cafe"], 9)], rule: layer).last,
            "+ (building=yes | building=house) & amenity!=cafe [0x13 resolution 24 continue]"
        )
    }

    func testOnlyARuleThatGoesOnIsALayer() throws {
        XCTAssertEqual(
            try added(
                [(["office": "yes"], 5)],
                otherwise: [(["amenity": "cafe"], 9)],
                rule: "building=* [0x13 resolution 24]"
            ),
            []
        )
    }

    /// The sheet may have moved it.
    func testTheLayerIsTheNumberThatTheSheetGivesIt() throws {
        let moved = ["@@ polygons", "- " + layer, "+ building=* [0x2e resolution 24 continue]"]
        XCTAssertEqual(
            try added([(["office": "yes"], 5)], otherwise: [(["amenity": "cafe"], 9)], to: moved).last,
            "+ building=* & office!=yes [0x2e resolution 24 continue]"
        )
    }
}
