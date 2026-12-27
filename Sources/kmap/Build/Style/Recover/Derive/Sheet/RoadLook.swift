/// How a road that goes on comes out. What is behind it is over the same road.
struct RoadLook {
    /// The pictures over it at the zooms of its rule, then its own number.
    private var numbers: [Int] = []
    private var furthest = GarminGrid.fullResolution

    init(_ rules: [[String]]) {
        for rule in rules {
            guard let line = DefaultRuleLine(file: "", rule: rule), let number = line.number else { continue }
            // One with a band is drawn at all its zooms.
            if line.isRoad || rule.last.flatMap(ZoomBand.init(of:)) == nil { numbers.append(number) }
            if line.isRoad, let band = SheetRuleText.band(of: rule) { furthest = band.low }
        }
    }

    /// The rule behind the road with the numbers of the road, further out than the road is drawn.
    /// - Parameter empty: the zooms without a number.
    func further(_ line: DefaultRuleLine, empty: (Int) -> ZoomSet) -> [String] {
        let rule = line.continuation.map { [line.text, $0] } ?? [line.text]
        guard let low = SheetRuleText.band(of: rule)?.low, low < furthest else { return [] }
        let band = ZoomBand(low: low, high: furthest - 1)
        return numbers.enumerated().filter { _, number in
            let empty = empty(number)
            return (band.low...band.high).contains { !empty.contains($0) }
        }.flatMap { at, number in
            let isOver = at < numbers.count - 1
            return SheetRuleText.pinned(isOver ? line.layered(to: number) : line.replacement(to: number), to: band)
        }
    }

    /// By the first line of the rule in our files: the rules that the sheet writes for it.
    static func entries(of sheet: [String]) -> [String: [[String]]] {
        var entries: [String: [[String]]] = [:]
        var old: String?, new: [String] = []
        for row in sheet + ["@@ "] {
            if row.hasPrefix("+ ") {
                new.append(String(row.dropFirst(2)))
                continue
            }
            if let replaced = old, !new.isEmpty { entries[replaced] = RuleText.rules(in: new) }
            if row.hasPrefix("@@ ") || !new.isEmpty { (old, new) = (nil, []) }
            if row.hasPrefix("- "), old == nil { old = String(row.dropFirst(2)) }
        }
        return entries
    }
}
