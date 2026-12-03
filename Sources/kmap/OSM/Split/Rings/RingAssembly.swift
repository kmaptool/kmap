import Foundation

/// Ways joined end to end into rings.
struct RingAssembly {
    /// A triangle and its first node again.
    private static let leastRingNodes = 4

    private(set) var closed: [[Int64]] = []
    private(set) var open: [[Int64]] = []

    private let pieces: [[Int64]]
    private let byEnd: [Int64: [Int]]
    private var isFree: [Bool]

    /// The last piece seeds a chain, and the lowest-numbered one sharing an end joins on.
    init(joining ways: [[Int64]]) {
        pieces = ways.filter { $0.count >= 2 }
        var byEnd: [Int64: [Int]] = [:]
        for (index, piece) in pieces.enumerated() {
            let first = piece[0], last = piece[piece.count - 1]
            byEnd[first, default: []].append(index)
            if last != first { byEnd[last, default: []].append(index) }
        }
        self.byEnd = byEnd
        isFree = [Bool](repeating: true, count: pieces.count)

        for seed in pieces.indices.reversed() where isFree[seed] {
            let chain = chain(from: seed)
            if chain.first == chain.last, chain.count >= Self.leastRingNodes {
                closed.append(chain)
            } else {
                open.append(chain)
            }
        }
    }

    private mutating func chain(from seed: Int) -> [Int64] {
        isFree[seed] = false
        // Reversed, it comes before `body`: growing the chain at the front moves nothing.
        var head: [Int64] = []
        var body = pieces[seed]
        while true {
            let first = head.last ?? body[0], last = body[body.count - 1]
            guard first != last, let next = freePiece(endingAt: first, or: last) else { break }
            isFree[next] = false
            let piece = pieces[next]
            if piece.first == last {
                body.append(contentsOf: piece.dropFirst())
            } else if piece.last == last {
                body.append(contentsOf: piece.reversed().dropFirst())
            } else if piece.last == first {
                head.append(contentsOf: piece.dropLast().reversed())
            } else {
                head.append(contentsOf: piece.dropFirst())
            }
        }
        return head.reversed() + body
    }

    private func freePiece(endingAt first: Int64, or last: Int64) -> Int? {
        let atFirst = byEnd[first]?.first { isFree[$0] }
        let atLast = byEnd[last]?.first { isFree[$0] }
        guard let atFirst, let atLast else { return atFirst ?? atLast }
        return min(atFirst, atLast)
    }
}
