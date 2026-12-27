import XCTest

@testable import kmap

final class DenseNodesTests: BlockTestCase {
    func testDenseNodesComeBackWithTheirIDsAndPlaces() {
        // With 3 nodes a running sum differs from a step.
        let b = decode(
            block(nodes: [
                RawNode(id: 1, lat: 445_000_000, lon: 335_000_000),
                RawNode(id: 2, lat: 445_000_100, lon: 335_000_200),
                RawNode(id: 1000, lat: 444_000_000, lon: 336_000_000)
            ])
        )
        XCTAssertEqual(b.nodes.rows.map(\.id), [1, 2, 1000])
        XCTAssertEqual(b.nodes.rows[0].lat, 44.5, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[0].lon, 33.5, accuracy: 1e-9)
        // 100 units of the usual granularity are 1e-5 deg.
        XCTAssertEqual(b.nodes.rows[1].lat, 44.50001, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[1].lon, 33.50002, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[2].lat, 44.4, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[2].lon, 33.6, accuracy: 1e-9)
    }

    func testNegativeCoordinatesSurviveTheDeltaChain() {
        let b = decode(
            block(nodes: [
                RawNode(id: 1, lat: -337_000_000, lon: -700_000_000),
                RawNode(id: 2, lat: 10_000_000, lon: -1_100_000_000)
            ])
        )
        XCTAssertEqual(b.nodes.rows[0].lat, -33.7, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[0].lon, -70.0, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[1].lat, 1.0, accuracy: 1e-9)
        XCTAssertEqual(b.nodes.rows[1].lon, -110.0, accuracy: 1e-9)
    }

    func testNodeTagsPairUpAndStopAtTheirTerminator() {
        let strings = ["", "highway", "crossing", "barrier", "gate", "name", "Zoll"]
        let b = decode(
            block(
                strings: strings,
                nodes: [
                    RawNode(id: 1, lat: 0, lon: 0, tags: [(1, 2)]),
                    RawNode(id: 2, lat: 0, lon: 0, tags: []),
                    RawNode(id: 3, lat: 0, lon: 0, tags: [(3, 4), (5, 6)])
                ]
            )
        )
        XCTAssertEqual(b.nodes.pairs(at: 0).map(\.0), ["highway"])
        XCTAssertEqual(b.nodes.pairs(at: 0).map(\.1), ["crossing"])
        XCTAssertTrue(b.nodes.pairs(at: 1).isEmpty)
        XCTAssertEqual(b.nodes.pairs(at: 2).map(\.0), ["barrier", "name"])
        XCTAssertEqual(b.nodes.pairs(at: 2).map(\.1), ["gate", "Zoll"])
    }

    func testABlockWithNoTagListAtAllLeavesEveryNodeUntagged() {
        let b = decode(
            block(nodes: [
                RawNode(id: 1, lat: 0, lon: 0),
                RawNode(id: 2, lat: 0, lon: 0)
            ])
        )
        XCTAssertEqual(b.nodes.count, 2)
        XCTAssertTrue(b.nodes.tags.isEmpty)
    }

    func testABlockWithoutAPlaceForEachNodeIsRefused() throws {
        func block(_ lats: [Int64], _ lons: [Int64]) -> [UInt8] {
            var bytes = ProtoWriter()
            bytes.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
            bytes.message(PBFSchema.primitiveGroup) { group in
                group.message(PBFSchema.groupDense) { dense in
                    dense.bytesField(PBFSchema.denseID, packedZigzag([1, 1]))
                    dense.bytesField(PBFSchema.denseLat, packedZigzag(lats))
                    dense.bytesField(PBFSchema.denseLon, packedZigzag(lons))
                }
            }
            return bytes.bytes
        }
        XCTAssertEqual(try decodeChecked(block([5, 5], [7, 7])).nodes.count, 2)
        for (lats, lons) in [([5], [7, 7]), ([5, 5], [7]), ([], [7, 7]), ([5, 5, 5], [7, 7])] as [([Int64], [Int64])] {
            XCTAssertThrowsError(try decodeChecked(block(lats, lons)), "\(lats) \(lons)") {
                guard case .unreadableBlock = $0 as? PBFError else { return XCTFail("\($0)") }
            }
        }
    }

    func testAStringIndexTooLargeForAnInt32DoesNotCrash() {
        let b = decode(
            block(
                strings: ["", "highway"],
                nodes: [RawNode(id: 1, lat: 0, lon: 0)],
                rawKeysVals: [1 << 40, 1, 0]
            )
        )
        XCTAssertEqual(b.nodes.count, 1)
    }

    func testCoordinatesThatOverflowAnInt64DoNotCrash() {
        let b = decode(
            block(
                granularity: 1 << 40,
                nodes: [RawNode(id: 1, lat: Int64.max / 2, lon: Int64.max / 2)]
            )
        )
        XCTAssertEqual(b.nodes.rows.map(\.id), [1])
    }

    func testATagListThatStopsMidPairLosesOnlyTheHalfPair() {
        let b = decode(
            block(
                strings: ["", "a", "b"],
                nodes: [
                    RawNode(id: 1, lat: 0, lon: 0),
                    RawNode(id: 2, lat: 0, lon: 0)
                ],
                rawKeysVals: [1, 2, 0, 1]
            )
        )
        XCTAssertEqual(b.nodes.count, 2)
        XCTAssertEqual(b.nodes.pairs(at: 0).map(\.0), ["a"])
        XCTAssertTrue(b.nodes.pairs(at: 1).isEmpty)
    }

    func testADenseTagRunThatEndsMidPairDoesNotCrash() throws {
        let url = path("oddtags.osm.pbf")
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(
            kind: "OSMData",
            payload: blockWithDenseTags([1], strings: ["", "a"])
        )
        try write(file, to: url)
        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), [1])
    }

    func testADenseTagRunWithNoTerminatorAtAllDoesNotCrash() throws {
        let url = path("noterm.osm.pbf")
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(
            kind: "OSMData",
            payload: blockWithDenseTags([1, 2], strings: ["", "a", "b"])
        )
        try write(file, to: url)
        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), [1])
        XCTAssertEqual(out.nodes[0].tags.map(\.0), ["a"])
    }

    func testEveryBlockHasItsOwnPlaces() throws {
        let url = path()
        try written(to: url) { w in
            for at in 1...40 { w.nodes([PBFNode(id: Int64(at), lat: Double(at), lon: -Double(at), tags: [])]) }
        }
        let found = try read(url).nodes
        XCTAssertEqual(found.map { $0.lat.rounded() }, (1...40).map(Double.init))
        XCTAssertEqual(found.map { $0.lon.rounded() }, (1...40).map { -Double($0) })
    }
}
