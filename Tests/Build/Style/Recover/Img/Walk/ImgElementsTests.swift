import XCTest

@testable import kmap

final class ImgElementsTests: XCTestCase {
    func testATileIsAskedAboutBeforeItIsRead() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-tiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        // Bodies that are no tile: read, they would throw.
        let junk = [UInt8](repeating: 1, count: 64)
        let img = try ImgFixture.container(
            [("63240001", "TRE", junk), ("63240001", "RGN", junk)],
            into: directory,
            signature: true
        )
        var tiles = 0, elements = 0
        XCTAssertThrowsError(
            try ImgElements(
                img: img,
                grounds: [ImgGround(BBox(minLon: -180, minLat: -90, maxLon: 180, maxLat: 90))],
                extendedAreasAndPoints: false
            ).read(
                tick: { elements += 1 },
                tile: {
                    tiles += 1
                    throw WalkStopped()
                }
            ) { _, _, _ in }
        ) { XCTAssertTrue($0 is WalkStopped, "\($0)") }
        XCTAssertEqual(tiles, 1)
        XCTAssertEqual(elements, 0, "a tile is not counted as an element")
    }

    /// Read in part, a map would pass for a smaller one.
    func testAMapWithADamagedTileIsRefused() throws {
        let directory = try scratchFolder()
        let whole = ImgFixtureTestCase.detail
        let bounds = BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51)
        let tre = TreFixture.tre(bounds: bounds, detail: whole), rgn = TreFixture.rgn(detail: whole)
        func read(_ files: [(String, String, [UInt8])], cut: Int = 0) throws -> Int {
            let img = try ImgFixture.container(files, into: directory)
            let bytes = try Data(contentsOf: img)
            try FileTools.write(bytes.dropLast(cut), to: img)
            var count = 0
            try ImgElements(img: img, grounds: [ImgGround(bounds)], extendedAreasAndPoints: true)
                .read(tick: {}) { _, _, _ in count += 1 }
            return count
        }
        let good = [("63000001", "TRE", tre), ("63000001", "RGN", rgn)]
        XCTAssertEqual(try read(good), 6)
        var unsigned = tre, flat = tre
        unsigned[4] = 0
        flat.replaceSubrange(0x25..<0x29, with: [0, 0, 0, 0])
        for (other, what) in [
            ([("63000002", "TRE", tre)], "no RGN"),
            ([("63000002", "TRE", unsigned), ("63000002", "RGN", rgn)], "no signature"),
            ([("63000002", "TRE", flat), ("63000002", "RGN", rgn)], "no levels")
        ] {
            XCTAssertThrowsError(try read(good + other), what) { error in
                guard case ImgReadError.malformed("63000002", let why) = error else { return XCTFail("\(error)") }
                XCTAssertTrue(why.contains(what), why)
            }
        }
        XCTAssertThrowsError(try read(good, cut: 600)) { error in
            guard case ImgReadError.cutShort = error else { return XCTFail("\(error)") }
        }
    }
}
