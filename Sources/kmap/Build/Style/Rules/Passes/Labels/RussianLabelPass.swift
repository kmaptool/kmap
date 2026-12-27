import Foundation

/// Russian names for what OSM leaves unnamed. A word is kept for 1 rule, the one below it, and read in
/// `<finalize>`, so a thing of 2 kinds is named as it is drawn, and a thing with 2 icons has the word
/// of each. With a number it stands ahead of every rule, as `inc/name` would take the number alone.
struct RussianLabelPass: RulePass {
    private static let marker = "# --- kmap: names for things OSM leaves unnamed"
    private static let words = WordList.rows(of: StyleAssets.russianLabels)
        .filter { !$0.key.isEmpty && !$0.value.isEmpty }

    /// Named by the rules that draw them, and by more than the tag: a gazebo is a shelter.
    private static let namedWhereDrawn: Set<String> = ["amenity=shelter", "man_made=water_well"]
    /// What a place offers: it is more exact than the kind, whichever rule draws the place.
    private static let detailKeys: Set<String> = ["cuisine", "sport"]

    func apply(to files: RuleFiles, log: Log) throws {
        var added = false
        for file in RuleFiles.drawing {
            let isAdded = try files.amend(file, unlessMarked: Self.marker) { text in
                Self.write(Self.words, into: &text, of: file)
                return true
            }
            if isAdded { added = true }
        }
        if added { log.append("\(Self.words.count) Russian labels for unnamed objects") }
    }

    private static func write(_ words: [(key: String, value: String)], into text: inout String, of file: String) {
        let details = words.filter { isDetail($0.key) }
        let kinds = words.filter { !isDetail($0.key) }
        // Any other word is more exact than a vague one.
        let byWeight = kinds.filter { !isVague($0.key) } + kinds.filter { isVague($0.key) }
        let isNamedElsewhere = { file == "points" && namedWhereDrawn.contains($0) }

        var lines = text.components(separatedBy: "\n")
        var order: [String] = []
        for rule in TypeRuleReader.rules(in: text).reversed() {
            let tags = Set(ConditionTags.distilled(from: [rule.condition]))
            let drawn = byWeight.filter { tag, _ in
                tags.contains(tag) || tags.contains(tag.prefix { $0 != "=" } + "=*")
            }
            order = drawn.map(\.key) + order
            let kept = drawn.filter { !isNamedElsewhere($0.key) }
                .flatMap { keeping($0.key, label: $0.value, file: file) }
            guard !kept.isEmpty else { continue }
            lines.insert("kmap:word=* { delete kmap:word }", at: rule.end + 1)
            lines.insert(contentsOf: kept, at: rule.line)
        }
        text = lines.joined(separator: "\n")

        // In the order of the drawing, those that nothing draws last.
        let labels = Dictionary(kinds, uniquingKeysWith: { first, _ in first })
        var seen: Set<String> = []
        let all = (order + kinds.map(\.key)).filter { seen.insert($0).inserted }
            .compactMap { tag in labels[tag].map { (tag: tag, label: $0) } }
        let ahead =
            details.flatMap { tag, label in
                numbered(tag, label: label, file: file) + plain(tag, label: label, file: file)
            } + all.flatMap { numbered($0.tag, label: $0.label, file: file) }
        RuleText.insert(block("From Assets/labels-ru.txt.", ahead), at: text.startIndex, in: &text)
        RuleText.prependToFinalize("\(marker), as drawn\nkmap:word=* & name!=* { name '${kmap:word}' }", in: &text)
        let left = all.filter { !isNamedElsewhere($0.tag) }
        let last = (left.filter { !isVague($0.tag) } + left.filter { isVague($0.tag) })
            .flatMap { plain($0.tag, label: $0.label, file: file) }
        RuleText.appendToFinalize(block("For what no word above has named, as a building.", last), in: &text)
    }

    private static func block(_ comment: String, _ rules: [String]) -> String {
        "\(marker) ---------------------------\n# \(comment)\n\n" + rules.joined(separator: "\n")
    }

    private static func isDetail(_ tag: String) -> Bool { detailKeys.contains(String(tag.prefix { $0 != "=" })) }

    /// Any other word is more exact.
    private static func isVague(_ tag: String) -> Bool { tag == "tourism=attraction" || tag.hasSuffix("=yes") }

    private static func numbered(_ tag: String, label: String, file: String) -> [String] {
        // mkgmap reads `!~` as `!` and `~`. "Pier 3" does not become "Pier Pier 3".
        let other = "!(ref ~ '(?iuU)\(JavaPattern.literal(label))\\b.*')"
        return conditions(tag, in: file).map { "\($0) & ref=* & \(other) { name '\(label) ${ref}' }" }
    }

    private static func plain(_ tag: String, label: String, file: String) -> [String] {
        conditions(tag, in: file).map { "\($0) { name '${ref}' | '\(label)' }" }
    }

    /// The name is tested at the end, as a rule between may give the raw value for one.
    private static func keeping(_ tag: String, label: String, file: String) -> [String] {
        conditions(tag, in: file, unnamed: "").map { "\($0) { add kmap:word='${ref}' | '\(label)' }" }
    }

    /// A brand, an operator or a ref is more exact than the word. A ref follows it: "Pier 9".
    private static func conditions(_ tag: String, in file: String, unnamed: String = " & name!=*") -> [String] {
        let isBarrier = tag.hasPrefix("barrier=")
        // A fenced school has `barrier=fence`, and the word would name the fence.
        if isBarrier, file == "polygons" { return [] }
        var condition = quoted(tag) + (isBarrier && file == "points" ? " & mkgmap:area2poi!=true" : "") + unnamed
        // The fence of a pitch is no pitch.
        if file == "lines", isDetail(tag) { condition += " & barrier!=*" }
        var out = [condition + " & brand!=* & operator!=*"]
        // No later rule names an open line, or any barrier, by a brand or an operator.
        if file == "lines" { out.append(condition + (isBarrier ? "" : " & is_closed()=false")) }
        return out
    }

    /// A semicolon in a value would end the statement.
    private static func quoted(_ tag: String) -> String {
        guard let equals = tag.firstIndex(of: "="), tag[equals...].contains(";") else { return tag }
        return "\(tag[...equals])'\(tag[tag.index(after: equals)...])'"
    }
}
