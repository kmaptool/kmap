import XCTest

@testable import kmap

final class EvidenceTests: MatchTestCase {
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

    func testWhatTwoCoresSawOfASourceIsJoined() {
        func seen(_ resolution: Int, _ extent: Double) -> Evidence {
            var code = CodeEvidence(kind: .line, type: 1)
            code.sightings[11] = SourceSighting(resolution: resolution, extent: extent)
            return Evidence(codes: ["L1": code])
        }
        var joined = SourceSighting(resolution: 24, extent: 30)
        joined.add(SourceSighting(resolution: 18, extent: 40))
        var whole = seen(24, 30)
        whole.merge(seen(18, 40))
        let sighting = whole.codes["L1"]?.sightings[11]
        XCTAssertEqual(sighting?.levels, ZoomSet([18, 24]))
        XCTAssertEqual(sighting?.finest, 24)
        XCTAssertEqual(sighting?.extent, joined.extent)
    }

    /// A border is a line for each of its relations, and tiles overlap.
    func testAWayDrawnTwiceHasItsOwnExtent() throws {
        let ring: [Int64] = [101, 104, 204, 201, 101]
        let index = try ground(
            nodes: ring.sorted().reduce(into: []) { if $0.last != $1 { $0.append($1) } },
            ways: [(10, ring, [("natural", "water")])]
        )
        let cells = index.ways[0].cells
        for kind in [ElementKind.line, .area] {
            var evidence = Evidence()
            for _ in 1...3 {
                evidence.record(
                    DumpedElement(kind: kind, type: 1, from: 0, count: Int32(cells.count)),
                    chain: cells[...],
                    in: index,
                    resolution: 24
                )
            }
            let sighting = evidence.codes[Evidence.key(kind, 1)]?.sightings[10]
            XCTAssertEqual(sighting?.extent, kind.extent(of: cells))
            XCTAssertGreaterThan(sighting?.extent ?? 0, 0)
        }
        let part = IndexedWay(id: 1, cells: Array(cells.dropLast()), tags: [:], isClosed: false)
        XCTAssertEqual(part.extent(as: .area), .infinity, "a part of a ring")
        XCTAssertEqual(part.extent(as: .line), GarminGrid.length(of: part.cells))
    }

    func testTheFilledHolesOfTwoCoresAreJoined() throws {
        let ring: [Int64] = [101, 104, 204, 201, 101]
        let wood = PBFRelation(
            id: 9,
            members: [.init(kind: 1, ref: 10, role: "inner"), .init(kind: 1, ref: 11, role: "inner")],
            tags: [("type", "multipolygon"), ("natural", "wood")]
        )
        let beside = ring.map { $0 + 10 }
        let index = try ground(
            nodes: (ring + beside).sorted().reduce(into: []) { if $0.last != $1 { $0.append($1) } },
            ways: [(10, ring, [("natural", "water")]), (11, beside, [("natural", "water")])],
            relations: [wood]
        )
        var whole = Evidence()
        for hole in [ring, beside] {
            var part = Evidence()
            let element = DumpedElement(kind: .area, type: 1, from: 0, count: Int32(hole.count))
            part.record(element, chain: hole.map(cell)[...], in: index)
            whole.merge(part)
        }
        XCTAssertEqual(whole.filledHoles, [10, 11])
    }

    func testTheElementsOfTheFullestLevelFurtherOutAreCounted() {
        func dump(_ elements: [(type: Int, level: Int16)]) -> ElementDump {
            var dump = ElementDump()
            for (type, level) in elements {
                dump.elements.append(DumpedElement(kind: .area, type: type, from: 0, count: 0))
                dump.resolutions.append(level)
            }
            return dump
        }
        var evidence = Evidence()
        let matches = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: 2)
        defer { matches.deallocate() }
        matches.initialize(repeating: EvidenceMatch.matched.rawValue)
        evidence.tally(
            dump([(1, 24), (2, 24)]),
            coarse: dump([(1, 22), (1, 20), (1, 20), (1, 20), (3, 20), (1, 18), (1, 18)]),
            matches: UnsafeBufferPointer(matches)
        )
        XCTAssertEqual(evidence.codes.mapValues(\.elements), ["A1": 1, "A2": 1])
        XCTAssertEqual(evidence.codes.mapValues(\.furtherOut), ["A1": 3, "A2": 0])
    }

    func testWhatALineAndAnAreaDrawIsMeasured() throws {
        let index = try ground(
            nodes: [1, 2, 3, 4, 101, 104, 201, 204],
            ways: [(10, [1, 2, 3, 4], [("highway", "path")]), (11, [101, 104, 204, 201, 101], [("natural", "wood")])]
        )
        var evidence = Evidence()
        let step = GarminGrid.length(of: [cell(1), cell(2)])
        let ring: [Int64] = [101, 104, 204, 201, 101]
        for (kind, chain) in [(ElementKind.line, [1, 2, 3, 4]), (.area, ring)] {
            for resolution in [24, 24, 20] {
                let match = evidence.record(
                    DumpedElement(kind: kind, type: 1, from: 0, count: Int32(chain.count)),
                    chain: chain.map(cell)[...],
                    in: index,
                    resolution: resolution
                )
                XCTAssertEqual(match, .matched)
            }
        }
        let path = try XCTUnwrap(evidence.codes["L1"]?.sightings[10])
        XCTAssertEqual(path.extent, step * 3, accuracy: 1)
        XCTAssertEqual(path.levels, ZoomSet([20, 24]))
        XCTAssertEqual(evidence.codes["L1"]?.resolutions, [24: 2, 20: 1])
        XCTAssertEqual(evidence.codes["A1"]?.sightings[11]?.extent, GarminGrid.area(of: ring.map(cell)))
    }

    func testALineIsSeenOnEachWayByItsShare() throws {
        let river = [("waterway", "river")]
        let index = try ground(nodes: Array(1...16), ways: [(10, Array(1...6), river), (11, Array(6...16), river)])
        let chain = (1...16).map { cell(Int64($0)) }
        var evidence = Evidence()
        evidence.record(
            DumpedElement(kind: .line, type: 1, from: 0, count: 16),
            chain: chain[...],
            in: index,
            resolution: 24
        )
        let seen = try XCTUnwrap(evidence.codes["L1"]?.sightings), whole = GarminGrid.length(of: chain)
        XCTAssertEqual(seen.keys.sorted(), [10, 11])
        // The node between them is of both.
        XCTAssertEqual(try XCTUnwrap(seen[10]).extent, GarminGrid.length(of: (1...6).map(cell)))
        XCTAssertEqual(try XCTUnwrap(seen[11]).extent, whole * 11 / 17, accuracy: 1)
    }
}
