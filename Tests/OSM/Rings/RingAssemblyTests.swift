import XCTest

@testable import kmap

final class RingAssemblyTests: XCTestCase {
    /// The plain scan, for comparison.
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

    /// In whichever order they are listed.
    func testAClosedWayIsARingOfItsOwnWhereAnotherTouchesIt() {
        let ring: [Int64] = [1, 2, 3, 4, 1], tail: [Int64] = [9, 8, 1]
        for ways in [[ring, tail], [tail, ring]] {
            XCTAssertEqual(RingAssembly(joining: ways).closed, [ring])
            XCTAssertEqual(RingAssembly(joining: ways).open, [tail])
        }
    }

    func testTheHalvesOfAnEightAreLoopsOfTheirOwn() {
        XCTAssertEqual(RingAssembly.loops(of: [1, 2, 3, 1]), [[1, 2, 3, 1]])
        XCTAssertEqual(RingAssembly.loops(of: [1, 2, 3, 1, 4, 5, 1]), [[1, 2, 3, 1], [1, 4, 5, 1]])
        XCTAssertEqual(RingAssembly.loops(of: [1, 2, 3, 4, 2, 5, 1]), [[2, 3, 4, 2], [1, 2, 5, 1]])
        XCTAssertEqual(RingAssembly.loops(of: [1, 2, 3, 2, 4, 1]), [[1, 2, 4, 1]], "a spike")
        XCTAssertEqual(RingAssembly.loops(of: [1, 2, 1]), [])
    }

    func testAMemberListedTwiceInOppositeDirectionsCountsOnce() {
        for ways in [[[1, 2, 3], [3, 4, 1], [3, 2, 1]], [[3, 2, 1], [1, 2, 3], [3, 4, 1]], [[1, 2, 3, 1], [1, 3, 2, 1]]]
            as [[[Int64]]]
        {
            let rings = RingAssembly(joining: ways)
            XCTAssertEqual(rings.closed.count, 1, "\(ways)")
            XCTAssertTrue(rings.open.isEmpty, "\(ways)")
        }
    }

    func testAMemberListedTwiceCountsOnce() {
        for ways in [[[3, 4, 1], [1, 2, 3], [3, 4, 1]], [[1, 2, 3, 4, 1], [1, 2, 3, 4, 1]]] as [[[Int64]]] {
            let rings = RingAssembly(joining: ways)
            XCTAssertEqual(rings.closed.map { Set($0) }, [[1, 2, 3, 4]])
            XCTAssertEqual(rings.closed.map(\.count), [5])
            XCTAssertTrue(rings.open.isEmpty)
        }
    }
}
