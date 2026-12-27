import Foundation

/// The keys or values a pass looks for, each with its kind.
struct KnownWords<Kind: Equatable & Sendable>: Sendable {
    private let words: [(bytes: [UInt8], kind: Kind)]
    /// The words of `n` bytes are `starts[n]..<starts[n + 1]`.
    private let starts: [Int]

    init(_ words: [(String, Kind)]) {
        let words = words.map { (bytes: Array($0.utf8), kind: $1) }
        let longest = words.map(\.bytes.count).max() ?? 0
        let byLength = (0...longest).map { length in words.filter { $0.bytes.count == length } }
        self.words = byLength.flatMap { $0 }
        starts = byLength.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1.count) }
    }

    /// Nil for any other string.
    func kind(of bytes: UnsafeRawBufferPointer) -> Kind? {
        guard bytes.count + 1 < starts.count else { return nil }
        for at in starts[bytes.count]..<starts[bytes.count + 1] where bytes.elementsEqual(words[at].bytes) {
            return words[at].kind
        }
        return nil
    }
}
