import XCTest

@testable import kmap

class DeriveTestCase: XCTestCase {
    var rules: DefaultRuleBook!

    var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("derive-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The railway rule over 2 lines, as mkgmap writes it. `[0x16 resolution 24]` and
        // `highway=corridor` repeat, so neither anchors alone.
        try FileTools.write(
            """
            highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            highway=trunk_link [0x09 road_class=4 road_speed=2 resolution 20]
            highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
            (railway=rail | railway=tram) & !(tunnel=yes)
                [0x14 resolution 22]
            highway=steps
                [0x16 resolution 24]
            highway=corridor
                [0x16 resolution 24]
            highway=corridor
                [0x17 resolution 24]
            natural=cliff {name '${name}'} [0x2b resolution 22]
            (barrier=gate | barrier=bollard) & kmap:on=path
                {add name='${barrier}'} [0x3200 resolution 24]
            """,
            to: folder.appendingPathComponent("lines")
        )
        try FileTools.write(
            """
            landuse=forest [0x50 resolution 19]
            landuse=forest & leaf_type=needleleaved [0x57 resolution 22]
            landuse=farmland [0x1c resolution 20]
            landuse=military [0x04 resolution 20]
            building=* & building!=no [0x13 resolution 24]
            """,
            to: folder.appendingPathComponent("polygons")
        )
        // A points file, so a point code can anchor a rule of its own.
        try """
        amenity=fuel [0x2f01 resolution 24]
        tourism=hotel [0x2c01 resolution 24]
        """.write(
            to: folder.appendingPathComponent("points"),
            atomically: true,
            encoding: .utf8
        )
        rules = DefaultRuleBookReader.book(from: folder)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func forCode(
        _ kind: ElementKind,
        _ type: Int,
        seed: inout Int64,
        _ counted: [(tags: [String: String], count: Int)]
    ) -> CodeEvidence {
        var out = CodeEvidence(kind: kind, type: type)
        for (tags, count) in counted {
            for _ in 0..<count {
                seed += 1
                out.sources[seed] = tags
            }
        }
        out.elements = out.sources.count
        return out
    }

    /// A code's key is its kind and unpadded hex type: `L2`, not `L02`.
    func derive(
        _ codes: [String: CodeEvidence],
        ground: [String: Int] = [:],
        typDefined: [ElementKind: Set<Int>] = [:]
    ) -> RecoveryReport {
        var report = RecoveryReport()
        // Thrown only on a stop: an error here is a failure, never an empty report.
        do {
            try StyleDerivation(evidence: Evidence(codes: codes), rules: rules, typDefined: typDefined, ground: ground)
                .derive(into: &report)
        } catch {
            XCTFail("derive threw \(error)")
        }
        return report
    }

    func derive(
        _ codes: [String: CodeEvidence],
        typDefined: [ElementKind: Set<Int>]
    ) -> RecoveryReport {
        var report = RecoveryReport()
        do {
            try StyleDerivation(
                evidence: Evidence(codes: codes),
                rules: DefaultRuleBookReader.book(from: folder),
                typDefined: typDefined
            ).derive(into: &report)
        } catch {
            XCTFail("derive threw \(error)")
        }
        return report
    }
}
