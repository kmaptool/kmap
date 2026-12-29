import Foundation

enum AssetEmbedderError: Error, CustomStringConvertible, LocalizedError {
    case missing(String)
    /// The text has the end of a literal in it.
    case wouldEscape(String)

    var description: String {
        switch self {
        case .missing(let path): return "missing asset: \(path)"
        case .wouldEscape(let path): return "\(path) contains the raw-string delimiter and cannot be embedded"
        }
    }
}
