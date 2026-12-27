import XCTest

@testable import kmap

final class PortMappingTests: XCTestCase {
    func testAPictureSeenOnASliverOfItsDrawingIsAStray() throws {
        let mapping = PortMapping(
            codesByTag: ["leisure=nature_reserve": ["A52": 3], "natural=wood": ["A52": 1000]],
            theirExtents: [:],
            rules: try rules("leisure=nature_reserve [0x16 resolution 18]\n"),
            theirZooms: [:],
            theirTyp: nil
        )
        XCTAssertEqual(mapping.seen["A52"]?.count, 1003)
        XCTAssertTrue(mapping.isStray(0x52, .polygon, 3))
        XCTAssertFalse(mapping.isStray(0x52, .polygon, 1000))
    }

    func testANumberTakesThePictureTheEvidenceHoldsBest() throws {
        let mapping = PortMapping(
            codesByTag: ["landuse=forest": ["A50": 40], "natural=wood": ["A51": 10]],
            theirExtents: [:],
            rules: try rules("landuse=forest [0x50 resolution 19]\nnatural=wood [0x50 resolution 19]\n"),
            theirZooms: [:],
            theirTyp: nil
        )
        XCTAssertEqual(PortOffers(mapping: mapping).all()[.polygon]?[0x50]?.keys.sorted(), [0x50, 0x51])
        XCTAssertEqual(mapping.ported().map(\.theirs), [0x50])
    }

    private func rules(_ polygons: String) throws -> RuleSetIndex {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("mapping-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try polygons.write(to: dir.appendingPathComponent("polygons"), atomically: true, encoding: .utf8)
        return try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))
    }
}
