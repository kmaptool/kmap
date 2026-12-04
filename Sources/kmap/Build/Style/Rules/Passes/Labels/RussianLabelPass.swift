import Foundation

/// Russian names for what OSM leaves unnamed. First, as the stock rules would write the tag value.
struct RussianLabelPass: RulePass {
    private static let words = WordList.rows(of: StyleAssets.russianLabels)
        .filter { !$0.key.isEmpty && !$0.value.isEmpty }

    func apply(to files: RuleFiles, log: Log) throws {
        let marker = "# --- kmap: names for things OSM leaves unnamed"
        var added = false
        for file in RuleFiles.drawing {
            let rules = Self.words.flatMap { Self.rules(for: $0.key, label: $0.value, file: file) }
            let block =
                marker + " ---------------------------\n"
                + "# From Assets/labels-ru.txt. First, as the stock rules would write the tag value.\n\n"
                + rules.joined(separator: "\n")
            if try files.prepend(block, marked: marker, to: file) { added = true }
        }
        if added { log.append("\(Self.words.count) Russian labels for unnamed objects") }
    }

    /// A brand, an operator or a ref says more than the word. A ref follows it: "Pier 9".
    private static func rules(for tag: String, label: String, file: String) -> [String] {
        let isBarrier = tag.hasPrefix("barrier=")
        // A fenced school has `barrier=fence`, and the word would name the fence.
        if isBarrier, file == "polygons" { return [] }
        let condition = quoted(tag) + (isBarrier && file == "points" ? " & mkgmap:area2poi!=true" : "") + " & name!=*"
        // mkgmap reads `!~` as `!` and `~`. "Pier 3" does not become "Pier Pier 3".
        let other = "!(ref ~ '(?iuU)\(JavaPattern.literal(label))\\b.*')"
        func pair(_ condition: String) -> [String] {
            [
                "\(condition) & ref=* & \(other) { name '\(label) ${ref}' }",
                "\(condition) { name '${ref}' | '\(label)' }"
            ]
        }
        var out = pair(condition + " & brand!=* & operator!=*")
        // No later rule names an open line, or any barrier, by a brand or an operator.
        if file == "lines" { out += pair(condition + (isBarrier ? "" : " & is_closed()=false")) }
        return out
    }

    /// A semicolon in a value would end the statement.
    private static func quoted(_ tag: String) -> String {
        guard let equals = tag.firstIndex(of: "="), tag[equals...].contains(";") else { return tag }
        return "\(tag[...equals])'\(tag[tag.index(after: equals)...])'"
    }
}
