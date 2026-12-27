@testable import kmap

extension AreaPoints {
    /// - Parameters:
    ///   - tags: the number of the points, how many areas have 1, and how many there are.
    ///   - key: a second tag of the first `having` of them.
    ///   - isOther: whether the points are those of the areas without it.
    ///   - nodes: how many of those with a point have a node of their own.
    static func of(
        _ tags: [String: (number: Int, pointed: Int, areas: Int)],
        _ key: String = "",
        having: Int = 0,
        isOther: Bool = false,
        nodes: Int = 0
    ) -> AreaPoints {
        var areas: [String: AreaTally] = [:], split: [String: [String: AreaTally]] = [:]
        for (tag, count) in tags {
            for at in 0..<count.areas {
                let isPointed = isOther ? at >= count.areas - count.pointed : at < count.pointed
                areas[tag, default: AreaTally()].add(isPointed ? [count.number] : [], hasNode: at < nodes)
                if at < having {
                    split[tag, default: [:]][key, default: AreaTally()]
                        .add(isPointed ? [count.number] : [], hasNode: at < nodes)
                }
            }
        }
        return AreaPoints(areas: areas, having: split)
    }

    static func + (one: AreaPoints, other: AreaPoints) -> AreaPoints {
        var sum = one
        sum += other
        return sum
    }
}
