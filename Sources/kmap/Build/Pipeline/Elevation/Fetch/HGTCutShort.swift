import Foundation

struct HGTCutShort: LocalizedError {
    let size: Int64
    let expected: Int

    var errorDescription: String? { "the converted tile is \(size) bytes, not \(expected)" }
}
