import Foundation

enum ContourTrouble: Error, CustomStringConvertible, LocalizedError {
    case notSquare(String)
    case noCell(String)
    case tooFine(String, Int)
    case tooManyNodes(Int)
    case tooManyLines(Int)
    case noRoomForIDs

    var description: String {
        switch self {
        case .notSquare(let name):
            "\(name) is not a square .hgt"
        case .noCell(let name):
            "\(name): the name is not a cell name such as N44E034.hgt"
        case .tooFine(let name, let side):
            "\(name): \(side) samples per side, too many for contour tracing"
        case .tooManyNodes(let count):
            "\(count) contour points in 1 degree cell, more than its share of ids -- use a wider interval"
        case .tooManyLines(let count):
            "\(count) contour lines in 1 degree cell, more than its share of ids -- use a wider interval"
        case .noRoomForIDs:
            "the ids exceed 64 bits; start them lower"
        }
    }

    var errorDescription: String? { description }
}
