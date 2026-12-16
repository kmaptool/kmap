import XCTest

@testable import kmap

final class BlockLanesTests: PBFTestCase {
    func testAPassByLanesNotesThePartsOfTheBlobs() throws {
        try write(
            (Int64(0)..<30).flatMap { id in
                rawBlob(
                    kind: PBFSchema.dataBlob,
                    payload: PBFBytes.mixedBlock(nodes: id < 20 ? [(id, 1, 1)] : [], ways: id < 20 ? [] : [(id, [1])])
                )
            },
            to: path()
        )
        _ = try PBFReader(url: path()).readConcurrently(make: { BlockNodes() })
        var ids: [Int64] = []
        try PBFReader(url: path()).readInOrder(make: { WayIDs() }) { scan in
            ids += scan.ids
            scan.ids = []
        }
        XCTAssertEqual(ids, Array(20..<30))
    }
}
