/// The areas of a sort by the numbers of the points inside them.
struct AreaTally {
    private struct Contents: Hashable {
        let numbers: [Int]
        let hasNode: Bool
        let isLater: Bool
    }

    private var inside: [Contents: Int] = [:]

    static func + (one: AreaTally, other: AreaTally) -> AreaTally {
        var sum = one
        sum.inside.merge(other.inside, uniquingKeysWith: +)
        return sum
    }

    /// - Parameters:
    ///   - numbers: in order.
    ///   - hasNode: whether a node of the same meaning is inside.
    ///   - isLater: whether the area was edited after the map was made.
    mutating func add(_ numbers: [Int], hasNode: Bool = false, isLater: Bool = false) {
        inside[Contents(numbers: numbers, hasNode: hasNode, isLater: isLater), default: 0] += 1
    }

    /// - Parameters:
    ///   - numbers: what counts as a point of theirs, nil for any.
    ///   - isAlone: whether an area with a node of its own counts as one without a point.
    func count(_ numbers: Set<Int>?, isAlone: Bool = false) -> AreaVotes {
        inside.reduce(into: AreaVotes()) { votes, areas in
            let found = areas.key.numbers
            let isPointed = numbers.map { !$0.isDisjoint(with: found) } ?? !found.isEmpty
            Self.add(areas, isPointed: isPointed && !(isAlone && areas.key.hasNode), to: &votes)
        }
    }

    /// The areas with a point of the number, and those of them with one of the others too.
    func beside(_ number: Int, _ others: Set<Int>) -> AreaVotes {
        inside.reduce(into: AreaVotes()) { votes, areas in
            guard areas.key.numbers.contains(number) else { return }
            let isBeside = areas.key.numbers.contains { $0 != number && others.contains($0) }
            Self.add(areas, isPointed: isBeside, to: &votes)
        }
    }

    private static func add(_ areas: (key: Contents, value: Int), isPointed: Bool, to votes: inout AreaVotes) {
        let count = AreaCount(areas: areas.value, pointed: isPointed ? areas.value : 0)
        if areas.key.isLater {
            votes.later = votes.later + count
        } else {
            votes.before = votes.before + count
        }
    }
}
