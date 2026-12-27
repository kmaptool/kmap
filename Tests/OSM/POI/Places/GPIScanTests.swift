import XCTest

@testable import kmap

final class GPIScanTests: XCTestCase {
    private let described = [("tourism", "attraction"), ("name", "Old mill"), ("description", "a water mill of 1880")]

    private func scanned(_ write: (PBFWriter) -> Void) throws -> GPIScan {
        let file = try scratchFolder().appendingPathComponent("a.osm.pbf"), writer = try PBFWriter(to: file)
        writer.header()
        write(writer)
        try writer.finish()
        let rules = PlaceRules(
            language: "en",
            nameOrder: ["name:en", "name"],
            codePage: CodePage.utf8,
            hidden: HiddenTags([])
        )
        var scan = GPIScan(rules: rules)
        try PBFReader(url: file).read(into: &scan)
        return scan
    }

    private func member(_ kind: OSMMemberKind, _ ref: Int64, _ role: String) -> PBFMember {
        PBFMember(kind: kind.rawValue, ref: ref, role: role)
    }

    /// A block without the way of a multipolygon is not read again.
    func testTheRangeIsOfAllTheWaysOfABlock() throws {
        let scan = try scanned { writer in
            writer.ways([7, 3, 9, 5].map { PBFWay(id: $0, refs: [1, 2], tags: [("highway", "track")]) })
        }
        XCTAssertEqual(scan.wayIDs, 3...9)
        XCTAssertNil(try scanned { $0.nodes([PBFNode(id: 1, lat: 44, lon: 33, tags: [])]) }.wayIDs)
    }

    func testANodeOffTheEarthIsNoPlace() throws {
        let tags = [("tourism", "museum"), ("description", "A mill of 1830, open daily")]
        let scan = try scanned { writer in
            writer.nodes(
                [(200.0, 0.0), (45, 181), (45, 34)].enumerated().map {
                    PBFNode(id: Int64($0) + 1, lat: $1.0, lon: $1.1, tags: tags)
                }
            )
        }
        XCTAssertEqual(scan.places.map(\.id), [.node(2), .node(3)])
    }

    func testOnlyWaysAreRingsOfAMultipolygon() throws {
        let scan = try scanned { writer in
            writer.relations([
                PBFRelation(
                    id: 1,
                    members: [
                        member(.node, 10, "outer"), member(.way, 11, "outer"),
                        member(.way, 12, ""), member(.way, 13, "inner"),
                        member(.way, 14, "entrance"), member(.relation, 15, "inner")
                    ],
                    tags: [("type", "multipolygon")] + described
                )
            ])
        }
        XCTAssertEqual(scan.multipolygons.map(\.members.outers), [[11, 12]])
        XCTAssertEqual(scan.multipolygons.map(\.members.inners), [[13]])
    }
}
