import XCTest

@testable import kmap

final class GEDTM30ConversionTests: XCTestCase {
    private let side = HGTGrid.oneArcSecond.side

    /// Returns the nodes with a height, and the file.
    private func write(_ file: Data) async throws -> (ground: Int, hgt: URL) {
        let index = try await GEDTM30Index(GEDTMFile(file)), spans = try await index.spans(of: Set(0..<16))
        let conversion = GEDTM30Conversion(layout: index.layout)
        let url = try scratchFolder().appendingPathComponent("cell.hgt")
        let ground = try conversion.write(cell(44, 10), to: url) { tile in
            guard let span = spans[tile] else { return nil }
            return try conversion.samples(file.subdata(in: Int(span.offset)..<Int(span.offset) + span.count))
        }
        return (ground, url)
    }

    /// The cell begins at row 2 of the raster. Halves are rounded away from 0.
    func testANodeIsAPixel() async throws {
        let (ground, hgt) = try await write(GEDTMFixture.file())
        XCTAssertEqual(ground, side * side - 1)
        XCTAssertEqual(FileTools.size(of: hgt), Int64(HGTGrid.oneArcSecond.bytes))
        for (row, column, height) in [
            (0, 0, 11), (0, 1, 11), (0, 2, -3), (0, 3, 11), (1, 1, 0), (1, 2, 11), (1021, 1023, 11), (1022, 1023, 51),
            (1021, 1024, 21), (1022, 1024, 61), (3600, 3600, 161)
        ] as [(Int, Int, Int16)] {
            XCTAssertEqual(try HGTFixture.sample(hgt, row, column), height, "\(row), \(column)")
        }
    }

    func testNothingIsWrittenForOpenSea() async throws {
        let (ground, hgt) = try await write(GEDTMFixture.file(sea: true))
        XCTAssertEqual(ground, 0)
        XCTAssertFalse(FileTools.exists(hgt))
    }

    func testATileThatDoesNotUnpackIsRefused() async throws {
        let layout = try await GEDTM30Index(GEDTMFile(GEDTMFixture.file())).layout
        XCTAssertThrowsError(try GEDTM30Conversion(layout: layout).samples(Data([1, 2, 3])))
    }
}
