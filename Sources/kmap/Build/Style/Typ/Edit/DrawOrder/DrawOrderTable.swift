import Foundation

/// The `[_drawOrder]` table of a TYP source, edited in its lines. A polygon missing from it is not
/// drawn.
enum DrawOrderTable {
    typealias Entry = (code: Int, level: Int, spelling: String)

    /// On a line of its own: the compiler refuses a comment after the level.
    static let addedNote = "; added by kmap"
    private static let header = "[_draworder]"

    static func range(in lines: [String]) -> Range<Int>? {
        guard let open = lines.firstIndex(where: { TypSyntax.header(of: $0) == header }) else { return nil }
        return open + 1..<TypSyntax.blockEnd(of: lines, from: open).end
    }

    static func entries(in lines: [String]) -> [Entry] {
        range(in: lines).map { lines[$0].compactMap(entry) } ?? []
    }

    /// `Type=0x04b,5`: the type, the level, 0 by default, and the spelling without the level.
    /// mkgmap reads no level past 32 bits. A comment after the level is skipped.
    static func entry(of line: String) -> Entry? {
        guard let (key, raw) = TypSyntax.entry(of: line.trimmingCharacters(in: .whitespacesAndNewlines)),
            key.caseInsensitiveCompare("Type") == .orderedSame
        else { return nil }
        let parts = raw.prefix { $0 != ";" }.split(separator: ",", maxSplits: 1)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = parts.first, let code = TypNumber.decoded(first) else { return nil }
        return (code, parts.count > 1 ? Int(Int32(parts[1]) ?? 0) : 0, "Type=\(first)")
    }

    static func spelling(of code: Int) -> String { "Type=\(TypeMeaning.hex(code))" }

    /// Whether the line above the entry is the note of kmap.
    static func hasNote(_ number: Int, in table: Range<Int>, of lines: [String]) -> Bool {
        number > table.lowerBound
            && lines[number - 1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == addedNote
    }

    /// After the last entry at or below the level, or at the top. Nothing without a table.
    static func place(_ entry: String, level: Int, noted: Bool = false, into lines: inout [String]) {
        guard let table = range(in: lines) else { return }
        let below = table.last { number in Self.entry(of: lines[number]).map { $0.level <= level } ?? false }
        let indent = table.isEmpty ? "" : TypSyntax.indentation(of: lines[table.lowerBound])
        let written = (noted ? [indent + addedNote] : []) + [indent + "\(entry),\(level)"]
        lines.insert(contentsOf: written, at: below.map { $0 + 1 } ?? table.lowerBound)
    }

    /// With the notes of kmap.
    static func remove(_ code: Int, from lines: inout [String]) {
        guard let table = range(in: lines) else { return }
        let entries = table.filter { entry(of: lines[$0])?.code == code }
        let notes = entries.filter { hasNote($0, in: table, of: lines) }.map { $0 - 1 }
        for number in (entries + notes).sorted(by: >) { lines.remove(at: number) }
    }

    /// Moves everything above `level` up by `room` levels.
    static func raise(above level: Int, by room: Int, in lines: inout [String]) {
        guard let table = range(in: lines) else { return }
        for number in table {
            guard let entry = entry(of: lines[number]), entry.level > level else { continue }
            lines[number] = TypSyntax.indentation(of: lines[number]) + "\(entry.spelling),\(entry.level + room)"
        }
    }

    /// The compiler refuses a note after the level, as in files of old versions of kmap.
    static func withoutTrailingNotes(_ text: String) -> String {
        var inside = false
        return text.components(separatedBy: "\n").map { line in
            if let found = TypSyntax.header(of: line) { inside = found == header }
            guard inside, TypSyntax.sets("Type", line), let cut = line.firstIndex(of: ";") else { return line }
            return line[..<cut].trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }
}
