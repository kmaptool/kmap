import XCTest

@testable import kmap

final class RingAssemblyTests: XCTestCase {
    /// The plain scan the index must match.
    private static func plainRings(pieces input: [[Int64]]) -> (closed: [[Int64]], open: [[Int64]]) {
        var pieces = input.filter { $0.count >= 2 }
        var closedIDs: [[Int64]] = []
        var open: [[Int64]] = []
        while var chain = pieces.popLast() {
            var grew = true
            while grew {
                grew = false
                if chain.first == chain.last { break }
                for (index, piece) in pieces.enumerated() {
                    if piece.first == chain.last {
                        chain.append(contentsOf: piece.dropFirst())
                    } else if piece.last == chain.last {
                        chain.append(contentsOf: piece.reversed().dropFirst())
                    } else if piece.last == chain.first {
                        chain.insert(contentsOf: piece.dropLast(), at: 0)
                    } else if piece.first == chain.first {
                        chain.insert(contentsOf: piece.reversed().dropLast(), at: 0)
                    } else {
                        continue
                    }
                    pieces.remove(at: index)
                    grew = true
                    break
                }
            }
            if chain.first == chain.last && chain.count > 3 { closedIDs.append(chain) } else { open.append(chain) }
        }
        return (closedIDs, open)
    }

    /// Some reversed, all shuffled, plus loose ends.
    private func pieces(using random: inout SplitMix64) -> [[Int64]] {
        var out: [[Int64]] = []
        var next: Int64 = 1
        for _ in 0..<Int.random(in: 1...4, using: &random) {
            let count = Int.random(in: 3...40, using: &random)
            let ids = (0..<count).map { next + Int64($0) }
            next += Int64(count)
            let ring = ids + [ids[0]]
            var at = 0
            while at < ring.count - 1 {
                let length = Int.random(in: 1...6, using: &random)
                let end = min(ring.count - 1, at + length)
                var piece = Array(ring[at...end])
                if Bool.random(using: &random) { piece.reverse() }
                out.append(piece)
                at = end
            }
        }
        for _ in 0..<Int.random(in: 0...3, using: &random) {
            let count = Int.random(in: 2...5, using: &random)
            out.append((0..<count).map { next + Int64($0) })
            next += Int64(count)
        }
        return out.shuffled(using: &random)
    }

    func testTheIndexedAssemblyMatchesThePlainScanOnEveryRing() {
        var random = SplitMix64(state: 20_260_930)
        for _ in 0..<300 {
            let pieces = pieces(using: &random)
            let built = RingAssembly(joining: pieces), plain = Self.plainRings(pieces: pieces)
            XCTAssertEqual(built.closed, plain.closed)
            XCTAssertEqual(built.open, plain.open)
        }
    }

    func testTheTimeOfAJoinGrowsWithThePieces() {
        func ring(_ count: Int) -> [[Int64]] { (0..<count).map { [Int64($0), Int64(($0 + 1) % count)] } }
        let built = RingAssembly(joining: ring(4000))
        XCTAssertEqual(built.closed.map(\.count), [4001])
        XCTAssertTrue(built.open.isEmpty)
        let growth = TimeGrowth.over4Times(1000, prepare: ring) { _ = RingAssembly(joining: $0) }
        XCTAssertLessThan(growth, TimeGrowth.mostOfLinear)
    }
}
