import Foundation

enum GPITrouble: Error, CustomStringConvertible, LocalizedError {
    case nothingToWrite
    case unknownCodePage(String)

    var description: String {
        switch self {
        case .nothingToWrite: "no described POIs found — nothing to write"
        case .unknownCodePage(let name): "no code page \(name) — cp1250 to cp1254, or utf8"
        }
    }

    var errorDescription: String? { description }
}
