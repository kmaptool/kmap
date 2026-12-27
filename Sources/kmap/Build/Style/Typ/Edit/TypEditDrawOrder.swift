import Foundation

/// The `[_drawOrder]` table of a TYP source: the level of each polygon. A polygon missing from it
/// is not drawn.
extension TypEdit {
    /// Written above an added entry, on a line of its own.
    static let addedNote = "; added by kmap"
    private static let tableHeader = "[_draworder]"

    private static func isAddedNote(_ line: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == addedNote
    }

    /// At the level given, or on top of everything.
    static func insertIntoDrawOrder(_ lines: inout [String], code: Int, level: Int?) {
        guard let table = drawOrderTable(in: lines) else { return }
        // On top, so that a new polygon is not hidden by ground cover.
        let highest = lines[table].compactMap { drawOrderEntry(of: $0)?.level }.max() ?? 1
        placeInDrawOrder(
            &lines,
            table: table,
            entry: "Type=\(TypeMeaning.hex(code))",
            level: level ?? highest,
            note: addedNote
        )
    }

    /// Moves a polygon to another level, or adds a missing one. The entry goes among those of its
    /// new level, with its spelling and the note of kmap above it.
    /// - Throws: `EditError.noDrawOrder` without a table, `.notALevel` below 1.
    static func setDrawOrderLevel(
        in source: TypSource,
        code: Int,
        to level: Int
    ) throws -> String {
        guard level >= 1 else { throw EditError.notALevel(level) }
        var lines = source.lines
        guard let table = drawOrderTable(in: lines) else { throw EditError.noDrawOrder }

        var spelling = "Type=\(TypeMeaning.hex(code))"
        var note: String?
        if let number = table.first(where: { drawOrderEntry(of: lines[$0])?.code == code }) {
            spelling = drawOrderEntry(of: lines[number])?.spelling ?? spelling
            // Only the note of kmap moves: a divider above the entry belongs to the group.
            if number > table.lowerBound,
                isAddedNote(lines[number - 1])
            {
                note = addedNote
            }
        }
        removeFromDrawOrder(&lines, code: code)
        guard let again = drawOrderTable(in: lines) else { throw EditError.noDrawOrder }
        placeInDrawOrder(&lines, table: again, entry: spelling, level: level, note: note)
        return lines.joined(separator: "\n")
    }

    /// Puts the `tints` over all of `covers` and the `woods` over the tints: the tints on 1 new
    /// level right over the highest cover, the woods above them in their own order. What was above
    /// that cover stays above the woods.
    /// - Returns: false where nothing was changed: no table, no tint or no wood in it, or all in
    /// that order already.
    @discardableResult
    static func layWoodsOverTints(
        _ lines: inout [String],
        tints: [Int],
        woods: [Int],
        covers: Set<Int>
    ) -> Bool {
        guard let table = drawOrderTable(in: lines) else { return false }
        let entries = table.compactMap { drawOrderEntry(of: lines[$0]) }
        let heldTints = entries.filter { tints.contains($0.code) }
        let heldWoods = entries.filter { woods.contains($0.code) }
        guard let lowestTint = heldTints.map(\.level).min(), let highestTint = heldTints.map(\.level).max(),
            let lowestWood = heldWoods.map(\.level).min()
        else { return false }
        let highestCover = entries.filter { covers.contains($0.code) }.map(\.level).max()
        if highestTint < lowestWood, (highestCover ?? Int.min) < lowestTint { return false }

        // Where the 2 go back in: over the highest cover, or where the lower of them was.
        let under = highestCover ?? (min(lowestTint, lowestWood) - 1)
        let woodLevels = Array(Set(heldWoods.map(\.level))).sorted()
        let room = 1 + woodLevels.count
        for code in (heldTints + heldWoods).map(\.code) { removeFromDrawOrder(&lines, code: code) }
        guard let rest = drawOrderTable(in: lines) else { return false }
        for number in rest {
            guard let entry = drawOrderEntry(of: lines[number]), entry.level > under else { continue }
            lines[number] = indentation(of: lines[number]) + "\(entry.spelling),\(entry.level + room)"
        }
        for tint in heldTints {
            guard let now = drawOrderTable(in: lines) else { return false }
            placeInDrawOrder(&lines, table: now, entry: tint.spelling, level: under + 1, note: nil)
        }
        for wood in heldWoods {
            guard let now = drawOrderTable(in: lines), let step = woodLevels.firstIndex(of: wood.level)
            else { return false }
            placeInDrawOrder(&lines, table: now, entry: wood.spelling, level: under + 2 + step, note: nil)
        }
        return true
    }

    /// Puts new polygons on levels of their own right over the highest of `woods`, each by its
    /// step, 0 the lowest. What was over the woods moves up.
    /// - Returns: false where nothing was changed: no table, or no wood in it.
    @discardableResult
    static func layOverWoods(_ lines: inout [String], lifted: [(code: Int, step: Int)], woods: [Int]) -> Bool {
        guard let table = drawOrderTable(in: lines), !lifted.isEmpty else { return false }
        let entries = table.compactMap { number in
            drawOrderEntry(of: lines[number]).map { (number: number, entry: $0) }
        }
        guard let top = entries.filter({ woods.contains($0.entry.code) }).map(\.entry.level).max()
        else { return false }
        let room = (lifted.map(\.step).max() ?? 0) + 1
        for (number, entry) in entries where entry.level > top {
            lines[number] = indentation(of: lines[number]) + "\(entry.spelling),\(entry.level + room)"
        }
        for one in lifted {
            removeFromDrawOrder(&lines, code: one.code)
            guard let now = drawOrderTable(in: lines) else { return false }
            placeInDrawOrder(
                &lines,
                table: now,
                entry: "Type=\(TypeMeaning.hex(one.code))",
                level: top + 1 + one.step,
                note: addedNote
            )
        }
        return true
    }

    /// After the last entry at or below its level, or at the top where none is. The note has a line
    /// of its own, as the compiler refuses a comment behind the level.
    private static func placeInDrawOrder(
        _ lines: inout [String],
        table: Range<Int>,
        entry: String,
        level: Int,
        note: String?
    ) {
        var at = table.lowerBound
        for number in table {
            guard let entry = drawOrderEntry(of: lines[number]), entry.level <= level
            else { continue }
            at = number + 1
        }
        let indent = table.isEmpty ? "" : indentation(of: lines[table.lowerBound])
        var written = [indent + "\(entry),\(level)"]
        if let note { written.insert(indent + note, at: 0) }
        lines.insert(contentsOf: written, at: at)
    }

    /// The lines of the `[_drawOrder]` table, read as the parser reads a block; nil
    /// without one.
    private static func drawOrderTable(in lines: [String]) -> Range<Int>? {
        guard let open = lines.firstIndex(where: { TypSource.header(of: $0) == tableHeader }) else { return nil }
        return open + 1..<TypSource.blockEnd(of: lines, from: open).end
    }

    /// With the note of kmap above it.
    static func removeFromDrawOrder(_ lines: inout [String], code: Int) {
        guard let table = drawOrderTable(in: lines) else { return }
        var going: Set<Int> = []
        for number in table where drawOrderEntry(of: lines[number])?.code == code {
            going.insert(number)
            if number > table.lowerBound,
                isAddedNote(lines[number - 1])
            {
                going.insert(number - 1)
            }
        }
        for number in going.sorted(by: >) { lines.remove(at: number) }
    }

    /// An entry as `Type=0x04b,5`: the type, its level (0 where none is given) and its spelling.
    /// Nil for any other line. mkgmap reads no level past 32 bits. A comment behind the level, from
    /// old versions of kmap, does not hide the entry.
    private static func drawOrderEntry(
        of line: String
    ) -> (code: Int, level: Int, spelling: String)? {
        guard let (key, raw) = TypSource.entry(of: line.trimmingCharacters(in: .whitespacesAndNewlines)),
            key.caseInsensitiveCompare("Type") == .orderedSame
        else { return nil }
        let value = raw.prefix { $0 != ";" }
        let parts = value.split(separator: ",", maxSplits: 1)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first else { return nil }
        guard let code = TypSource.decodedInteger(first) else { return nil }
        let level = parts.count > 1 ? Int(Int32(parts[1]) ?? 0) : 0
        return (code, level, "Type=\(first)")
    }
}
