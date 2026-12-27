import Foundation

enum GEDTM30Trouble: Error, CustomStringConvertible, LocalizedError {
    case notTIFF
    case unsupported(String)
    case truncated

    var description: String {
        switch self {
        case .notTIFF: "the GEDTM30 file is not a TIFF"
        case .unsupported(let what): "unsupported GEDTM30 layout: \(what)"
        case .truncated: "a GEDTM30 tile ends early"
        }
    }
}
