import Foundation

enum SummitTileTrouble: Error, CustomStringConvertible, LocalizedError {
    case notSquare(String, Int)
    /// The folder of the copy.
    case unwritten(URL, Error)

    var description: String {
        switch self {
        case .notSquare(let name, let bytes): "\(name) is not square: \(bytes) bytes"
        case .unwritten(_, let error): ErrorWords.of(error)
        }
    }

    var errorDescription: String? { description }
}
