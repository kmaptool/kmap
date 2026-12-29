/// Gives polygons their levels.
enum DrawOrderEdit {
    /// At the level given, or on the highest, where no ground cover hides it.
    static func insert(_ code: Int, into lines: inout [String], level: Int?) {
        let highest = DrawOrderTable.entries(in: lines).map(\.level).max() ?? 1
        DrawOrderTable.place(DrawOrderTable.spelling(of: code), level: level ?? highest, noted: true, into: &lines)
    }

    /// Moves a polygon to another level, or adds a missing one. Its spelling and the note of kmap
    /// stay.
    /// - Throws: `TypEditError.noDrawOrder` without a table, `.notALevel` below 1.
    static func setLevel(in source: TypSource, code: Int, to level: Int) throws -> String {
        guard level >= 1 else { throw TypEditError.notALevel(level) }
        var lines = source.lines
        guard let table = DrawOrderTable.range(in: lines) else { throw TypEditError.noDrawOrder }
        // Another comment above the entry belongs to the group.
        let at = table.first { DrawOrderTable.entry(of: lines[$0])?.code == code }
        let noted = at.map { DrawOrderTable.hasNote($0, in: table, of: lines) } ?? false
        let spelling = at.flatMap { DrawOrderTable.entry(of: lines[$0])?.spelling }
        DrawOrderTable.remove(code, from: &lines)
        DrawOrderTable.place(
            spelling ?? DrawOrderTable.spelling(of: code),
            level: level,
            noted: noted,
            into: &lines
        )
        return lines.joined(separator: "\n")
    }
}
