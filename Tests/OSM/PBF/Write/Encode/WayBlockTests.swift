import XCTest

@testable import kmap

final class WayBlockTests: PBFTestCase {
    private func run(of ways: [PBFWay]) -> WayRun {
        var run = WayRun()
        var place: [String: Int32] = [:]
        func local(_ word: String) -> Int32 {
            if let known = place[word] { return known }
            run.strings.append(word)
            place[word] = Int32(run.strings.count - 1)
            return Int32(run.strings.count - 1)
        }
        for way in ways {
            for (key, value) in way.tags {
                let keyPlace = local(key), valuePlace = local(value)
                run.tags.append(keyPlace)
                run.tags.append(valuePlace)
            }
            run.append(way.id, way.refs[...])
        }
        return run
    }

    func testAWayKeepsItsRefsInOrderIncludingRepeats() throws {
        let out = try roundTrip { writer in
            writer.ways([
                PBFWay(
                    id: 7,
                    refs: [5, 5, 900, 4, 900],
                    tags: [("highway", "track")]
                )
            ])
        }
        XCTAssertEqual(out.ways.count, 1)
        XCTAssertEqual(out.ways[0].refs, [5, 5, 900, 4, 900])
        XCTAssertEqual(out.ways[0].tags.map(\.0), ["highway"])
    }

    func testAWayWithNoTagsWritesNoTagFields() throws {
        let out = try roundTrip { writer in
            writer.ways([PBFWay(id: 1, refs: [1, 2], tags: [])])
        }
        XCTAssertTrue(out.ways[0].tags.isEmpty)
    }

    func testWayRunsWriteTheBytesTheWaysThemselvesWrite() throws {
        var ways: [PBFWay] = []
        for i in 0..<400 {
            var tags: [(String, String)] = [("highway", i % 2 == 0 ? "path" : "track")]
            if i % 6 == 0 { tags.append(("name", "Тропа \(i % 9)")) }
            if i % 10 == 0 { tags = [] }
            let step: Int64 = i % 3 == 0 ? 1 : -4
            var refs: [Int64] = []
            for k in 0..<(2 + i % 9) { refs.append(5_000_000_000 + Int64(i) * 17 + Int64(k) * step) }
            ways.append(PBFWay(id: Int64(90 + i), refs: refs, tags: tags))
        }
        let plain = try bytes("plain.pbf") { $0.ways(ways) }
        let whole = run(of: ways)
        XCTAssertEqual(try bytes("a.pbf") { $0.ways(runs: [(whole, 0..<400)]) }, plain)
        let first = run(of: Array(ways[..<77])), second = run(of: Array(ways[77...]))
        XCTAssertEqual(
            try bytes("b.pbf") { $0.ways(runs: [(first, 0..<77), (second, 0..<200), (second, 200..<323)]) },
            plain
        )
        XCTAssertEqual(
            try bytes("c.pbf") { $0.ways(runs: [(whole, 30..<31)]) },
            try bytes("d.pbf") { $0.ways([ways[30]]) }
        )
    }

    /// No reader takes a block past the size allowed.
    func testABlockIsCutBySizeToo() throws {
        // Steps of 10 bytes.
        let refs = (0..<2000).map { $0 % 2 == 0 ? Int64.max / 2 : -Int64.max / 2 }
        let ways = (1...1000).map { PBFWay(id: $0, refs: refs, tags: [("highway", "way \($0 % 7)")]) }
        let run = run(of: ways)
        let blobs = BlockCutter.blobs(WayBlock.self, of: [(run, 0..<run.count)])
        XCTAssertEqual(blobs.count, 2)
        for case .toCompress(_, let payload) in blobs {
            XCTAssertLessThan(payload.count, PBFSchema.usualUncompressedBlob + 50_000)
        }
        let byRuns = try bytes("a.pbf") { $0.ways(runs: [(run, 0..<run.count)]) }
        XCTAssertEqual(byRuns, try bytes("b.pbf") { $0.ways(ways) })
        let found = try read(path("a.pbf")).ways
        XCTAssertEqual(found.map(\.id), ways.map(\.id))
        XCTAssertEqual(found.map { $0.tags[0].1 }, ways.map { $0.tags[0].1 })
        XCTAssertTrue(found.allSatisfy { $0.refs == refs })
    }
}
