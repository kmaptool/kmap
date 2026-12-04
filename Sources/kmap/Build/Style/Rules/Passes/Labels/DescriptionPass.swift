import Foundation

/// OSM `description` in an address field, shown when an object is opened, or in its label. In
/// Russian first on a Russian map alone, as elsewhere it would be question marks.
struct DescriptionPass: RulePass {
    private static let marker = "# --- kmap: descriptions"

    let carrier: BuildRecipe.DescriptionCarrier
    let cyrillic: Bool

    func apply(to files: RuleFiles, log: Log) throws {
        guard carrier != .off else { return }
        var patched = 0
        for file in RuleFiles.drawing {
            let added =
                try carrier.tag.map { try files.prepend(fieldRules($0), marked: Self.marker, to: file) }
                ?? addLabelRules(to: file, of: files)
            if added { patched += 1 }
        }
        guard patched > 0 else { return }
        log.append("descriptions carried in \(carrier.tag ?? "the name") (\(patched) rule file(s))")
    }

    /// Actions alone, so the rules below still draw the object.
    private func fieldRules(_ field: String) -> String {
        """
        \(Self.marker) -------------------------------------------------
        # The OSM description in a field of the card. The map does not draw it.

        \(rules(when: "") { "set \(field)='${\($0)}'" })
        """
    }

    /// In `<finalize>`: set earlier, it would keep out the height of a summit. Marked, as an
    /// object drawn twice is described once.
    private func addLabelRules(to file: String, of files: RuleFiles) throws -> Bool {
        let label = "mkgmap:label:1"
        let added = Self.labelConditions(in: file).map {
            rules(when: "\(label)=* & kmap:described!=yes & " + $0) {
                "set \(label)='${\(label)} (${\($0)})'; set kmap:described=yes"
            }
        }
        return try files.amend(file, unlessMarked: Self.marker) { text in
            // The stock viewpoint has the description in its name.
            text = text.replacingOccurrences(
                of: "{name '${name} - ${description}' | '${name}'}",
                with: "{name '${name}'}"
            )
            if !text.contains("\n<finalize>") { text += "\n<finalize>\n" }
            let block = """
                \(Self.marker) -------------------------------------------------
                # The OSM description in brackets after the label.

                \(added.joined(separator: "\n"))
                """
            RuleText.insert(block, at: text.endIndex, in: &text)
            return true
        }
    }

    /// The first label of a road is its number, and the notes of a summit are about its height.
    private static func labelConditions(in file: String) -> [String] {
        switch file {
        case "points": return ["natural!=peak & natural!=volcano & natural!=saddle & "]
        case "lines":
            return ["highway!=* & ", "highway ~ '(path|track|footway|bridleway|steps|via_ferrata)' & ref!=* & "]
        default: return [""]
        }
    }

    private func rules(when condition: String, action: (String) -> String) -> String {
        let order = cyrillic ? ["description:ru", "description", "description:en"] : ["description:en", "description"]
        return order.enumerated().map { at, tag in
            condition + tag + "=*" + order[..<at].map { " & \($0)!=*" }.joined() + " { " + action(tag) + " }"
        }.joined(separator: "\n")
    }
}
