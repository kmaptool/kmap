/// How large the elements of a map are, in powers of 2, by number and by level.
struct ElementSizes: Sendable {
    private struct Step: Hashable {
        let level: Int32
        let size: Int32
    }

    /// By number, then by level and size: how many elements.
    private var numbers: [Int: [Step: Int]] = [:]

    mutating func add(_ kind: ElementKind, _ type: Int, at level: Int, _ extent: Double) {
        let step = Step(level: Int32(level), size: extent < 1 ? 0 : 1 + Int32(extent.exponent))
        numbers[Evidence.slot(kind, type), default: [:]][step, default: 0] += 1
    }

    mutating func add(_ other: ElementSizes) {
        numbers.merge(other.numbers) { $0.merging($1, uniquingKeysWith: +) }
    }

    /// By level: how many elements of the number are of the size or larger. Nil where the map lacks it.
    func counts(_ kind: ElementKind, _ type: Int, from size: Int = 0) -> [Int: Int]? {
        numbers[Evidence.slot(kind, type)]?.reduce(into: [:]) { counts, seen in
            if seen.key.size >= size { counts[Int(seen.key.level), default: 0] += seen.value }
        }
    }

    /// By level: the size that half of the elements reach.
    func middles(_ kind: ElementKind) -> [Int: Int] {
        var all: [Int: [Int: Int]] = [:]
        for (slot, counts) in numbers where Evidence.code(ofSlot: slot)?.kind == kind {
            for (step, count) in counts { all[Int(step.level), default: [:]][Int(step.size), default: 0] += count }
        }
        return all.compactMapValues { counts in
            var left = counts.values.reduce(0, +) / 2
            for (size, count) in counts.sorted(by: { $0.key < $1.key }) {
                if left < count { return size }
                left -= count
            }
            return nil
        }
    }
}
