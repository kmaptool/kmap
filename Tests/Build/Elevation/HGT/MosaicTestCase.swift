import XCTest

@testable import kmap

/// Rasters of a few samples and the mosaics of them.
class MosaicTestCase: XCTestCase {
    static let arcSecond = 1.0 / 3600
    private(set) var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    /// The first sample is on the north-west corner of the cell. The steps are in arc-seconds. Past
    /// `width` and `height` the raster has no heights.
    func raster(
        _ cell: DegreeCell,
        width: Int = 4,
        height: Int = 4,
        lonStep: Double = 1,
        latStep: Double = 1,
        _ heights: (_ row: Int, _ column: Int) -> Float
    ) throws -> URL {
        let url = folder.appendingPathComponent("\(cell.name).tif")
        let file = TIFFBuilder.cell(
            cell,
            width: width,
            height: height,
            steps: (lon: lonStep, lat: latStep),
            heights
        )
        try FileTools.write(file, to: url)
        return url
    }

    func mosaic(_ rasters: URL...) -> ElevationMosaic {
        ElevationMosaic { cell in rasters.first { $0.lastPathComponent == "\(cell.name).tif" } }
    }

    func wholeRaster(_ cell: DegreeCell, of byte: UInt8, lonStep: Double = 1, broken: Int? = nil) throws -> URL {
        let url = folder.appendingPathComponent("\(cell.name).tif")
        try FileTools.write(try TIFFBuilder.wholeCell(cell, of: byte, lonStep: lonStep, broken: broken), to: url)
        return url
    }
}
