import Foundation

enum HideableCatalogueParser {
    static func parse(_ text: String) -> [HideableFeature] {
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
                    tag: pendingTag,
                    substitutions: pendingRules
                )
            )
            pendingID = nil; pendingName = nil; pendingTag = nil; pendingRules = []
        }

        for line in TextLines.of(text) {
            if line.hasPrefix("@@ ") {
                flush()
                category = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                flush()
                pendingID = String(line[line.index(after: line.startIndex)..<close])
                pendingName = String(line[line.index(after: close)...])
                    .trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("tag: ") {
                pendingTag = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("points: ") {
                let rule = String(line.dropFirst("points: ".count))
                pendingRules.append(("points", rule, HiddenRule.text(hiding: rule, tag: pendingTag)))
            }
        }
        flush()
        return out
    }
}
