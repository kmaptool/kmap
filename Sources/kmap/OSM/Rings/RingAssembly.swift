import Foundation

/// The rings of a multipolygon, whose ways are pieces of them in any order and direction.
struct RingAssembly {
    /// Of a ring: a triangle and the node that closes it.
    static let fewestNodes = 4

    private(set) var closed: [[Int64]] = []
    private(set) var open: [[Int64]] = []

    private let pieces: [[Int64]]
    private let byEnd: [Int64: [Int]]
    private var isFree: [Bool]

    /// The last piece seeds a chain, and the lowest-numbered one sharing an end joins on. A piece
    /// that is closed is a ring of its own, also where a chain touches it. A member listed twice
    /// counts once, in either direction.
    init(joining ways: [[Int64]]) {
        var pieces: [[Int64]] = []
        var byEnd: [Int64: [Int]] = [:], loops: [Int64: [Int]] = [:]
        for piece in ways where piece.count >= 2 {
            let first = piece[0], last = piece[piece.count - 1], isLoop = first == last
            let known = (isLoop ? loops[first] : byEnd[first]) ?? []
            if known.contains(where: { pieces[$0] == piece || pieces[$0].elementsEqual(piece.reversed()) }) { continue }
            if isLoop {
                loops[first, default: []].append(pieces.count)
            } else {
                byEnd[first, default: []].append(pieces.count)
                byEnd[last, default: []].append(pieces.count)
            }
            pieces.append(piece)
        }
        self.pieces = pieces
        self.byEnd = byEnd
        isFree = [Bool](repeating: true, count: pieces.count)

        for seed in pieces.indices.reversed() where isFree[seed] {
            let chain = chain(from: seed)
            if chain.first == chain.last, chain.count >= Self.fewestNodes {
                closed.append(chain)
            } else {
                open.append(chain)
            }
        }
    }

    /// The parts of a closed ring that meet in a node, as the 2 halves of an 8. Without those of 2
    /// nodes, which have no area.
    static func loops(of ring: [Int64]) -> [[Int64]] {
        var loops: [[Int64]] = [], path: [Int64] = [], places: [Int64: Int] = [:]
        for node in ring {
            if let start = places[node] {
                let loop = path[start...] + [node]
                if loop.count >= fewestNodes { loops.append(Array(loop)) }
                for left in path[(start + 1)...] { places[left] = nil }
                path.removeSubrange((start + 1)...)
            } else {
                places[node] = path.count
                path.append(node)
            }
        }
        return loops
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
