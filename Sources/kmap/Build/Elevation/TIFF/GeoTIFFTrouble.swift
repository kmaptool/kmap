import Foundation

enum GeoTIFFTrouble: Error, CustomStringConvertible, LocalizedError {
    case notTIFF
    case bigTIFF
    case unsupported(String)
    case truncated
    /// The samples are not those of the cell, or of a part of it alone.
    case elsewhere(DegreeCell)

    var description: String {
        switch self {
        case .notTIFF: "not a TIFF file"
        case .bigTIFF: "BigTIFF is not supported"
        case .unsupported(let what): "unsupported GeoTIFF: \(what)"
        case .truncated: "the file ends in the middle of a tile"
        case .elsewhere(let cell): "the raster does not cover \(cell.name)"
        }
    }
}
