import Foundation

@testable import kmap

extension GroundCount {
    static func of(_ present: Int = 0, absent: Int = 0, near: Int = 0, far: Int = 0) -> GroundCount {
        func seen(_ count: Int) -> Sighting { Sighting(count: count, extent: Double(count)) }
        var count = GroundCount()
        count.add(seen(present), isDrawn: true)
        count.add(seen(absent), isDrawn: false)
        count.see(seen(near), isClose: true)
        count.see(seen(far), isClose: false)
        return count
    }
}

extension RuleCounts {
    /// Of objects that go through the rules in a folder.
    /// - Parameter squares: those of roads that are mapped as areas.
    static func of(
        _ objects: [([String: String], GroundCount)],
        squares: [([String: String], GroundCount)] = [],
        _ kind: ElementKind,
        in folder: URL
    ) -> RuleCounts {
        let numbers = ObjectNumbers(directory: folder)
        let all = objects.map { ($0, false) } + squares.map { ($0, true) }
        let counts = all.reduce(into: [GroundKind: GroundCount]()) { counts, one in
            let (object, isSquare) = one
            let reading = numbers.read(kind.onMap, object.0)
            guard let tag = TagMeaning.of(object.0) else { return }
            let kind = GroundKind(
                tag: tag,
                given: reading.numbers ?? .none,
                rule: reading.rule,
                passed: reading.passed,
                isSquare: isSquare
            )
            counts[kind, default: GroundCount()] += object.1
        }
        return RuleCounts([kind.onMap: counts], numbers)
    }
}
