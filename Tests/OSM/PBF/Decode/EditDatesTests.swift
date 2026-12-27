import XCTest

@testable import kmap

final class EditDatesTests: BlockTestCase {
    func testNodesHaveTheirDatesAsRunningSums() throws {
        // 1 date is missing.
        let block = nodes([1, 2, 3, 4], dates: [500, 510, 490])
        XCTAssertEqual(try edits(block), ["n1": 500, "n2": 510, "n3": 490, "n4": nil])
    }

    func testDatesAreInUnitsOfTheBlock() throws {
        XCTAssertEqual(try edits(nodes([1], dates: [500], granularity: 2000)), ["n1": 1000])
        XCTAssertEqual(try edits(nodes([1], dates: [1_700_000_000_500], granularity: 1)), ["n1": 1_700_000_000])
    }

    func testABlockWithoutDatesHasNone() throws {
        XCTAssertEqual(try edits(block(nodes: [RawNode(id: 1, lat: 0, lon: 0)])), ["n1": nil])
        XCTAssertEqual(try edits(block(ways: [RawWay(id: 2, refs: [1, 3])], relations: 1)), ["w2": nil, "r1": nil])
    }

    func testAWayAndARelationHaveTheirDate() throws {
        let block = elements { info in
            info.varintField(1, 7)
            info.varintField(PBFSchema.infoDate, 1234)
            info.varintField(3, 99)
        }
        // The next way has no date of its own.
        XCTAssertEqual(try edits(block), ["w5": 1234, "w6": nil, "r7": 1234])
    }

    func testDamageInTheDatesIsRefused() {
        let long: (inout ProtoWriter) -> Void = {
            $0.key(PBFSchema.infoDate, Wire.lengthDelimited); $0.varint(1 << 40)
        }
        var info = ProtoWriter()
        long(&info)
        for block in [elements(long), nodes([1], info: info.bytes)] {
            XCTAssertThrowsError(try edits(block)) {
                guard case .unreadableBlock = $0 as? PBFError else { return XCTFail("\($0)") }
            }
        }
    }

    func testDatesOfAnotherWireTypeAreRefused() {
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupDense) { dense in
                dense.bytesField(PBFSchema.denseID, packedZigzag([1]))
                dense.varintField(PBFSchema.denseInfo, 5)
                dense.bytesField(PBFSchema.denseLat, packedZigzag([1]))
                dense.bytesField(PBFSchema.denseLon, packedZigzag([1]))
            }
        }
        XCTAssertThrowsError(try edits(block.bytes))
    }

    func testABlockTakesNoDatesOfTheOneBefore() throws {
        var sink = EditSink(), buffers = DecodeBuffers()
        for bytes in [nodes([1], dates: [500]), block(nodes: [RawNode(id: 2, lat: 0, lon: 0)])] {
            try bytes.withUnsafeBytes { _ = try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
        }
        XCTAssertEqual(sink.edits, ["n1": 500, "n2": nil])
    }

    func testWhoDoesNotAskForDatesIsNotStoppedByThem() throws {
        var sink = CollectedElements(), buffers = DecodeBuffers()
        try nodes([1], info: [0xFF]).withUnsafeBytes {
            _ = try BlockDecoder.decode($0, into: &sink, buffers: &buffers)
        }
        XCTAssertEqual(sink.nodes.count, 1)
    }

    private func edits(_ block: [UInt8]) throws -> [String: Int64?] {
        var sink = EditSink(), buffers = DecodeBuffers()
        try block.withUnsafeBytes { _ = try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
        return sink.edits
    }

    private func nodes(_ ids: [Int64], dates: [Int64], granularity: Int64? = nil) -> [UInt8] {
        var info = ProtoWriter()
        info.bytesField(1, packedPlain(ids))
        info.bytesField(PBFSchema.infoDate, packedZigzag(deltas(dates)))
        return nodes(ids, info: info.bytes, granularity: granularity)
    }

    private func nodes(_ ids: [Int64], info: [UInt8], granularity: Int64? = nil) -> [UInt8] {
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
        if let granularity { block.varintField(PBFSchema.dateGranularity, granularity) }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupDense) { dense in
                dense.bytesField(PBFSchema.denseID, packedZigzag(deltas(ids)))
                dense.bytesField(PBFSchema.denseInfo, info)
                dense.bytesField(PBFSchema.denseLat, packedZigzag(ids.map { _ in 1 }))
                dense.bytesField(PBFSchema.denseLon, packedZigzag(ids.map { _ in 1 }))
            }
        }
        return block.bytes
    }

    private func elements(_ info: (inout ProtoWriter) -> Void) -> [UInt8] {
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
        block.message(PBFSchema.primitiveGroup) { group in
            for id in Int64(5)...6 {
                group.message(PBFSchema.groupWays) { way in
                    way.varintField(PBFSchema.elementID, id)
                    if id == 5 { way.message(PBFSchema.elementInfo, info) }
                    way.bytesField(PBFSchema.wayRefs, packedZigzag([1, 1]))
                }
            }
            group.message(PBFSchema.groupRelations) { relation in
                relation.varintField(PBFSchema.elementID, 7)
                relation.message(PBFSchema.elementInfo, info)
            }
        }
        return block.bytes
    }
}
