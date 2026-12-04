import Foundation

/// The `@@ file` / `- old` / `+ new` sheet of the icon redirects, a person's reassignments and
/// `kmap recover`.
enum SubstitutionSheet {
    static func parse(_ text: String) -> [SubstitutionEntry] { located(in: TextLines.of(text)).map(\.entry) }

    /// Each entry with its `@@` line and its own lines. Adjacent `-` lines are 1 entry: half a
    /// replaced rule would make mkgmap refuse the style. Anything between them ends the entry, so a
    /// `-` with no `+` deletes that rule alone.
    static func located(in lines: [String]) -> [(entry: SubstitutionEntry, header: Int?, lines: [Int])] {
        var out: [(entry: SubstitutionEntry, header: Int?, lines: [Int])] = []
        var header: Int?
        var file = ""
        var old: [String] = [], new: [String] = [], own: [Int] = []
        var previousWasMinus = false

        func flush() {
            if !old.isEmpty { out.append((SubstitutionEntry(file: file, old: old, new: new), header, own)) }
            (old, new, own) = ([], [], [])
        }

        for (index, line) in lines.enumerated() {
            let isMinus = line.hasPrefix("- ")
            if line.hasPrefix("@@ ") {
                flush()
                header = index
                file = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if isMinus {
                if !previousWasMinus { flush() }
                old.append(String(line.dropFirst(2)))
                own.append(index)
            } else if line.hasPrefix("+ ") {
                new.append(String(line.dropFirst(2)))
                own.append(index)
            }
            previousWasMinus = isMinus
        }
        flush()
        return out
    }
}
