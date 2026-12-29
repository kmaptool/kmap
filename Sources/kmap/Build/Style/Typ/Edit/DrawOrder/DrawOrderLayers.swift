/// Lays the woods, the tints of settlements and the open ground over one another.
enum DrawOrderLayers {
    /// Puts the `tints` on 1 new level over all of `covers`, and the `woods` above them in their
    /// own order. What was above the covers stays above the woods.
    /// - Returns: false where nothing was changed.
    @discardableResult
    static func layWoodsOverTints(
        _ lines: inout [String],
        tints: [Int],
        woods: [Int],
        covers: Set<Int>
    ) -> Bool {
        let entries = DrawOrderTable.entries(in: lines)
        let heldTints = entries.filter { tints.contains($0.code) }
        let heldWoods = entries.filter { woods.contains($0.code) }
        guard let lowestTint = heldTints.map(\.level).min(), let highestTint = heldTints.map(\.level).max(),
            let lowestWood = heldWoods.map(\.level).min()
        else { return false }
        let highestCover = entries.filter { covers.contains($0.code) }.map(\.level).max()
        if highestTint < lowestWood, (highestCover ?? Int.min) < lowestTint { return false }

        // Over the highest cover, or where the lower of the 2 was.
        let under = highestCover ?? (min(lowestTint, lowestWood) - 1)
        let woodLevels = Set(heldWoods.map(\.level)).sorted()
        for entry in heldTints + heldWoods { DrawOrderTable.remove(entry.code, from: &lines) }
        DrawOrderTable.raise(above: under, by: 1 + woodLevels.count, in: &lines)
        for tint in heldTints { DrawOrderTable.place(tint.spelling, level: under + 1, into: &lines) }
        for (step, level) in woodLevels.enumerated() {
            for wood in heldWoods where wood.level == level {
                DrawOrderTable.place(wood.spelling, level: under + 2 + step, into: &lines)
            }
        }
        return true
    }

    /// Puts new polygons right over the highest of `woods`, each on the level of its step. What was
    /// over the woods moves up.
    /// - Returns: false without a wood in the table.
    @discardableResult
    static func layOverWoods(_ lines: inout [String], lifted: [(code: Int, step: Int)], woods: [Int]) -> Bool {
        let levels = DrawOrderTable.entries(in: lines).filter { woods.contains($0.code) }.map(\.level)
        guard let top = levels.max(), let highestStep = lifted.map(\.step).max() else { return false }
        DrawOrderTable.raise(above: top, by: highestStep + 1, in: &lines)
        for one in lifted {
            DrawOrderTable.remove(one.code, from: &lines)
            DrawOrderTable.place(
                DrawOrderTable.spelling(of: one.code),
                level: top + 1 + one.step,
                noted: true,
                into: &lines
            )
        }
        return true
    }
}
