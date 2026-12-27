@testable import kmap

extension UndrawnRules {
    /// Of numbers whose objects are all left out.
    static func of(_ numbers: [ElementKind: Set<Int>]) -> UndrawnRules {
        var count = GroundCount()
        count.add(Sighting(count: 10, extent: 10), isDrawn: false)
        return UndrawnRules(
            numbers: Dictionary(
                uniqueKeysWithValues: numbers.map { kind, numbers in
                    let counts = numbers.map { number in
                        let given = RuledNumbers(numbers: [number], own: number, isCertain: true)
                        return (GroundKind(tag: "a=b", given: given), count)
                    }
                    let left = UndrawnNumbers(
                        Dictionary(uniqueKeysWithValues: counts),
                        kind.onMap,
                        codes: [:],
                        close: numbers
                    )
                    return (kind.onMap, left)
                }
            )
        )
    }
}
