import Foundation

enum ContourTrouble: Error, CustomStringConvertible, LocalizedError {
    case tooManyNodes(Int)
    case tooManyLines(Int)
    case noRoomForIDs

    var description: String {
        switch self {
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
