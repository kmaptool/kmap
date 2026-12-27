import Foundation

/// OSM `description` in brackets after the label. In `<finalize>`, after every pass that names a
/// thing there: set earlier, it would keep out the height of a summit.
struct DescriptionLabelPass: RulePass {
    private static let marker = "# --- kmap: descriptions"
    private static let label = "mkgmap:label:1"

    let cyrillic: Bool

    func apply(to files: RuleFiles, log: Log) throws {
        var patched = 0
        for file in RuleFiles.drawing where try addRules(to: file, of: files) { patched += 1 }
        guard patched > 0 else { return }
        log.append("descriptions added to labels in brackets (\(patched) rule file(s))")
    }

    /// Marked, as an object drawn twice is described once.
    private func addRules(to file: String, of files: RuleFiles) throws -> Bool {
        let label = Self.label
        let added = Self.conditions(in: file).map {
            DescriptionRules.text(when: "\(label)=* & kmap:described!=yes & " + $0, cyrillic: cyrillic) {
                "set \(label)='${\(label)} (${\($0)})'; set kmap:described=yes"
            }
        }
        return try files.amend(file, unlessMarked: Self.marker) { text in
            // The stock viewpoint has the description in its name.
            text = text.replacingOccurrences(
                of: "{name '${name} - ${description}' | '${name}'}",
                with: "{name '${name}'}"
            )
            let block = """
                \(Self.marker) -------------------------------------------------
                # The OSM description in brackets after the label.

                \(added.joined(separator: "\n"))
                """
            RuleText.appendToFinalize(block, in: &text)
            return true
        }
    }

    /// The first label of a road is its number, and the notes of a summit are about its height.
    private static func conditions(in file: String) -> [String] {
        switch file {
        case "points": return ["natural!=peak & natural!=volcano & natural!=saddle & "]
        case "lines":
            return ["highway!=* & ", "highway ~ '(path|track|footway|bridleway|steps|via_ferrata)' & ref!=* & "]
        default: return [""]
        }
    }
}
