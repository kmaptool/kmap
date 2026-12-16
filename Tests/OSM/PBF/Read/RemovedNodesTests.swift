import XCTest

@testable import kmap

final class RemovedNodesTests: PBFTestCase {
    private func file(
        _ name: String,
        tagged: [Int64] = [],
        untagged: [Int64] = [],
        ways: [[Int64]],
        members: [Int64] = [],
        feature: String? = PBFSchema.locationsFeature
    ) throws -> PBFReader {
        var header = ProtoWriter()
        for feature in PBFSchema.requiredFeatures { header.stringField(PBFSchema.headerRequiredFeature, feature) }
        if let feature { header.stringField(PBFSchema.headerOptionalFeature, feature) }
        let url = path(name)
        let elements = try bytes("elements-\(name)") { writer in
            writer.nodes(tagged.map { PBFNode(id: $0, lat: 1, lon: 1, tags: [("ref", "1")]) })
            writer.nodes(untagged.map { PBFNode(id: $0, lat: 1, lon: 1, tags: []) })
            writer.ways(ways.enumerated().map { PBFWay(id: Int64($0 + 1), refs: $1, tags: []) })
            if !members.isEmpty {
                let nodes = members.map { PBFMember(kind: OSMMemberKind.node.rawValue, ref: $0, role: "") }
                let way = PBFMember(kind: OSMMemberKind.way.rawValue, ref: 2, role: "")
                writer.relations([PBFRelation(id: 1, members: nodes + [way], tags: [])])
            }
        }
        try write(rawBlob(kind: "OSMHeader", payload: header.bytes) + elements, to: url)
        return PBFReader(url: url)
    }

    private func assertRefused(_ reader: PBFReader, line: UInt = #line) {
        for pass in passes(reader) {
            XCTAssertThrowsError(try pass.get(), line: line) {
                guard case .removedNodes = $0 as? PBFError else { return XCTFail("\($0)", line: line) }
            }
        }
    }

    private func assertRead(_ reader: PBFReader, line: UInt = #line) {
        for pass in passes(reader) { XCTAssertNoThrow(try pass.get(), line: line) }
    }

    private func passes(_ reader: PBFReader) -> [Result<Void, Error>] {
        [
            Result { _ = try reader.nodeBounds() },
            Result { try reader.readInOrder(make: { BlockNodes() }) { $0.clear() } },
            Result { try reader.readInOrder(blobs: [1], make: { BlockNodes() }) { $0.clear() } },
            Result { _ = try reader.readConcurrently(make: { BlockNodes() }) }
        ]
    }

    func testAFileWithoutTheUntaggedNodesOfItsWaysIsRefused() throws {
        assertRefused(try file("none", ways: [[1, 2, 3], [4, 5]]))
        assertRefused(try file("some", tagged: [1, 9], ways: [[1, 2, 3], [4, 5]]))
        assertRefused(try file("each", tagged: [1, 4], untagged: [9], ways: [[1, 2, 3], [4, 5]]))
    }

    /// As with `--keep-member-nodes`.
    func testAFileWithOnlyTheMembersOfRelationsKeptIsRefused() throws {
        assertRefused(try file("members", tagged: [1], untagged: [2], ways: [[1, 2, 3], [4, 5]], members: [2]))
        // Way 2 is a member, not node 2.
        assertRead(try file("cut", tagged: [1], untagged: [2, 4], ways: [[1, 2, 3], [4, 5]], members: [4]))
    }

    func testAFileWithTheNodesIsRead() throws {
        assertRead(try file("kept", tagged: [1], untagged: [2, 3, 4, 5], ways: [[1, 2, 3], [4, 5]]))
        assertRead(try file("all-tagged", tagged: [1, 2], ways: [[1, 2]]))
    }

    func testACutFileIsRead() throws {
        assertRead(try file("edge", untagged: [2, 4], ways: [[1, 2, 3], [], [4, 5]]))
        assertRead(try file("outside", untagged: [1, 2], ways: [[8, 9], [1, 2]]))
    }

    func testWaysWithoutNodesAreReadWhereTheHeaderNamesNoLocations() throws {
        for feature in [nil, "Sort.Type_then_ID"] {
            assertRead(try file("plain", tagged: [1], ways: [[2, 3]], feature: feature))
        }
    }

    func testAFileWithoutWaysIsRead() throws {
        assertRead(try file("nodes", tagged: [1], ways: []))
    }
}
