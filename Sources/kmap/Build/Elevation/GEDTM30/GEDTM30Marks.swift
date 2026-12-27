import Foundation

/// Empty files for the cells that the source has nothing for, so that a rebuild sends no request.
struct GEDTM30Marks {
    let directory: URL
    /// A newer edition is requested afresh.
    let edition: String

    /// For a cell of nodata alone.
    func sea(_ cell: DegreeCell) -> URL {
        directory.appendingPathComponent("\(cell.name).\(edition).sea")
    }

    /// For a cell the raster does not have whole.
    func outside(_ cell: DegreeCell) -> URL {
        directory.appendingPathComponent("\(cell.name).\(edition).out")
    }

    func leaveSea(_ cell: DegreeCell) throws {
        try FileTools.fill(sea(cell), with: Data())
        // Older versions left the edition out.
        FileTools.removeIfPresent(directory.appendingPathComponent("\(cell.name).sea"))
    }

    func leaveOutside(_ cell: DegreeCell) throws {
        try FileTools.fill(outside(cell), with: Data())
    }

    func has(_ cell: DegreeCell) -> Bool { FileTools.exists(sea(cell)) || isOutside(cell) }

    func isOutside(_ cell: DegreeCell) -> Bool { FileTools.exists(outside(cell)) }
}
