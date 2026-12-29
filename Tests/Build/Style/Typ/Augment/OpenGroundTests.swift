import XCTest

@testable import kmap

final class OpenGroundTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("augment-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    private func write(_ text: String, as name: String = "style.txt") throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileTools.write(text, to: url)
        return url
    }

    /// The usual order: the tints over all vegetation.
    private static let settled = """
        [_id]
        FID=1
        ProductCode=1
        CodePage=1252
        [end]

        [_drawOrder]
        Type=0x027,1
        Type=0x059,2
        Type=0x04e,3
        Type=0x050,3
        Type=0x055,3
        Type=0x003,4
        Type=0x010,4
        Type=0x01a,4
        Type=0x013,5
        [end]

        [_polygon]
        Type=0x10
        Xpm="0 0 2 0"
        "1 c #E9E5DD"
        "2 c #404040"
        String=0x00,Residential
        [end]

        [_polygon]
        Type=0x59
        Xpm="0 0 2 0"
        "1 c #B8DCA0"
        "2 c #1E401E"
        String=0x00,Woodland
        [end]
        """

    private func levels(in text: String) -> [Int: Int] {
        Dictionary(uniqueKeysWithValues: TypSource.parse(text).drawOrder.map { ($0.code, $0.level) })
    }

    /// With a patched mkgmap each kind of open ground has a copy on a free number, on a level over
    /// the woods. The option lists the pairs and the woods.
    func testOpenGroundGetsACopyOverTheWoods() throws {
        let meadow =
            Self.settled
            + "\n\n[_polygon]\nType=0x55\nXpm=\"0 0 2 0\"\n\"1 c #D0E8B0\"\n\"2 c #304030\"\n"
            + "String=0x00,Grassland\n[end]\n"
        let url = try write(meadow)
        let scratch = folder.appendingPathComponent("build", isDirectory: true)

        let result = try XCTUnwrap(TypAugment.prepare(url, into: scratch, liftingOpenGround: true))
        let text = try String(contentsOf: result.url, encoding: .utf8)
        let source = TypSource.parse(text)
        let order = levels(in: text)

        XCTAssertEqual(result.shapeLift, "--x-shape-lift=0x55>0x5c:0x59,0x50")
        XCTAssertEqual(source.section(.polygon, 0x5c)?.englishLabel, "Grassland", "the same picture")
        XCTAssertEqual(order[0x55], 3, "the meadow itself stays under the tints")
        XCTAssertEqual(order[0x50], 6)
        XCTAssertEqual(order[0x5c], 8, "its copy over the woods, a step above the floor copies")
        XCTAssertEqual(order[0x1a], 9, "and what was over the woods over the copy too")
    }

    /// Without the lift only the order counts, and a glade across a wood is under it.
    func testWithoutTheLiftNoCopyIsAdded() throws {
        let meadow =
            Self.settled
            + "\n\n[_polygon]\nType=0x55\nXpm=\"0 0 2 0\"\n\"1 c #D0E8B0\"\n\"2 c #304030\"\n"
            + "String=0x00,Grassland\n[end]\n"
        let url = try write(meadow)
        let scratch = folder.appendingPathComponent("build", isDirectory: true)

        let result = try XCTUnwrap(TypAugment.prepare(url, into: scratch))
        let source = TypSource.parse(try String(contentsOf: result.url, encoding: .utf8))

        XCTAssertNil(result.shapeLift)
        XCTAssertNil(source.section(.polygon, 0x5c))
        XCTAssertTrue(result.woodsLaidOver, "the order is still put right")
    }
}
