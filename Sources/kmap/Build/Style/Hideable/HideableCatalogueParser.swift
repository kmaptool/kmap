import Foundation

enum HideableCatalogueParser {
    static func parse(_ text: String) -> [HideableFeature] {
        let lines = TextLines.of(text)
        // A tag that has an entry of its own is hidden only there.
        let listed = Set(lines.compactMap(tag))
        var out: [HideableFeature] = []
        var category = "Other"
        var pendingID: String?
        var pendingName: String?
        var pendingTag: String?
        var pendingRules: [(String, String, String)] = []

        func flush() {
            guard let id = pendingID, let name = pendingName, !pendingRules.isEmpty else { return }
            out.append(
                HideableFeature(
                    id: id,
                    name: name,
                    category: category,
                    note: "",
                    tags: HiddenRule.tags(of: pendingRules.map(\.1), tag: pendingTag)
                        .filter { $0 == pendingTag || !listed.contains($0) },
                    substitutions: pendingRules
                )
            )
            pendingID = nil; pendingName = nil; pendingTag = nil; pendingRules = []
        }

        for line in lines {
            if line.hasPrefix("@@ ") {
                flush()
                category = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                flush()
                pendingID = String(line[line.index(after: line.startIndex)..<close])
                pendingName = String(line[line.index(after: close)...])
                    .trimmingCharacters(in: .whitespaces)
            } else if let tag = tag(in: line) {
                pendingTag = tag
            } else if line.hasPrefix("points: ") {
                let rule = String(line.dropFirst("points: ".count))
                pendingRules.append(("points", rule, HiddenRule.text(hiding: rule, tag: pendingTag)))
            }
        }
        flush()
        return out
    }

    private static func tag(in line: String) -> String? {
        let mark = "tag: "
        return line.hasPrefix(mark) ? line.dropFirst(mark.count).trimmingCharacters(in: .whitespaces) : nil
    }
}
