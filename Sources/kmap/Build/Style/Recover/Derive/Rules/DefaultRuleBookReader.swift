import Foundation

/// Reads the rules of a style.
struct DefaultRuleBookReader {
    private var byTag: [String: [DefaultRuleLine]] = [:]
    private var unopened: [String: [DefaultRuleLine]] = [:]
    private var filesOf: [String: Set<String>] = [:]
    private var firstRules: [String: [String]] = [:]
    private var resolutions: [String: [Int]] = [:]
    private var absent = AbsentTags()
    private var emitted: Set<String> = []

    private var book: DefaultRuleBook {
        DefaultRuleBook(
            byTag: byTag,
            unopened: unopened,
            filesOf: filesOf,
            firstRules: firstRules,
            resolutions: resolutions,
            absent: absent,
            emitted: emitted
        )
    }

    static func book(from directory: URL = StyleFolders.base) -> DefaultRuleBook {
        var reader = DefaultRuleBookReader()
        for file in ["lines", "polygons", "points"] {
            guard
                let text = try? String(
                    contentsOf: directory.appendingPathComponent(file),
                    encoding: .utf8
                )
            else { continue }
            // With the includes, as the build reads them. A line keeps its real path for the
            // sheet.
            var sources: [(name: String, text: String)] = [(file, text)]
            for row in text.components(separatedBy: "\n") {
                let trimmed = row.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("include '"),
                    let close = trimmed.dropFirst(9).firstIndex(of: "'")
                else { continue }
                let name = String(trimmed.dropFirst(9)[..<close])
                guard
                    let sub = try? String(
                        contentsOf: directory.appendingPathComponent(name),
                        encoding: .utf8
                    )
                else { continue }
                sources.append((name, sub))
            }
            for (name, text) in sources {
                reader.read(name: name, kindFile: file, text: text)
            }
        }
        return reader.book
    }

    private mutating func read(name: String, kindFile file: String, text: String) {
        filesOf[file, default: []].insert(name)
        absent.made.formUnion(RuleText.tagsSet(in: text))
        for rule in ZoomRuleScan.rules(in: text.components(separatedBy: "\n")) {
            if let open = rule.type.range(of: "0x"),
                let value = Int(
                    rule.type[open.upperBound...].prefix(while: \.isHexDigit),
                    radix: 16
                )
            {
                emitted.insert(file + ":" + String(value, radix: 16))
            }
        }
        // The sheet replaces raw lines.
        let rows = text.components(separatedBy: "\n")
        var seen: [String: Int] = [:]
        for row in rows {
            seen[row.trimmingCharacters(in: .whitespaces), default: 0] += 1
        }
        var pendingCondition: String?
        for raw in rows {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else {
                pendingCondition = nil
                continue
            }
            // The type is on the next line.
            guard let open = RuleText.typeStart(of: trimmed) else {
                pendingCondition = RuleCondition.isAsking(trimmed) ? trimmed : nil
                continue
            }
            // A type line may open with actions.
            let before = RuleCondition.withoutActions(String(trimmed[..<open]))
                .trimmingCharacters(in: .whitespaces)
            let onItsOwn = before.isEmpty
            let condition = onItsOwn ? (pendingCondition ?? "") : String(trimmed[..<open])
            pendingCondition = nil
            guard RuleCondition.isAsking(condition) else { continue }
            // Only a condition unique in its kind names 1 rule for a substitution.
            if onItsOwn, seen[condition] != 1 { continue }
            guard
                let line = onItsOwn
                    ? DefaultRuleLine(file: name, text: condition, continuation: raw)
                    : DefaultRuleLine(file: name, text: trimmed)
            else { continue }
            // By the leading tag pair: `landuse=forest | landuse=wood` is under both.
            emitted.insert(file + ":" + line.code)
            if name == file, (firstRules[file]?.count ?? 0) < 64 {
                firstRules[file, default: []].append(line.text)
            }
            // The source map has none, so it is no evidence of the rule.
            if MapMark.isDrawn(by: condition) { continue }
            let resolution = RuleCondition.resolution(of: onItsOwn ? trimmed : line.text)
            let pairs = RuleCondition.leadingPairs(of: condition)
            if pairs.isEmpty { unopened[file, default: []].append(line) }
            for pair in pairs {
                byTag[pair, default: []].append(line)
                if let resolution, let key = pair.split(separator: "=").first {
                    resolutions[file + ":" + key, default: []].append(resolution)
                }
            }
        }
    }
}
