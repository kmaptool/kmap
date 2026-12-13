import Foundation

struct SplitAreasTrouble: LocalizedError, Equatable {
    let line: Int
    let text: String

    var errorDescription: String? { "line \(line) is not an area: \(text)" }
}
