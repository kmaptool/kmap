import Foundation

/// The default rules by tag. A recovered meaning becomes a sheet line only by naming the exact
/// rule it replaces.
struct DefaultRuleBook {
    private var byTag: [String: [DefaultRuleLine]] = [:]
    /// Rules that no telling tag opens, by kind of file.
    private var unopened: [String: [DefaultRuleLine]] = [:]
    private var filesOf: [String: Set<String>] = [:]
    /// For a new rule: the line it goes above, and the zooms of that kind.
    private var firstRules: [String: [String]] = [:]
    private var resolutions: [String: [Int]] = [:]
    private(set) var absent = AbsentTags()
    /// Per file: no rule is moved onto a number in use.
    private var emitted: Set<String> = []

    static func load(from directory: URL = StyleFolders.base) -> DefaultRuleBook {
        var book = DefaultRuleBook()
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
                book.read(name: name, kindFile: file, text: text)
            }
        }
        return book
    }

    static func file(for kind: ElementKind) -> String {
        switch kind {
        case .point: return "points"
        case .line: return "lines"
        case .area: return "polygons"
        }
    }

    func kind(ofFile name: String) -> ElementKind? {
        ElementKind.allCases.first { filesOf[Self.file(for: $0)]?.contains(name) == true }
    }

    func allLines(forKind kindFile: String) -> [DefaultRuleLine] {
        let files = filesOf[kindFile] ?? [kindFile]
        var seen = Set<String>()
        var out: [DefaultRuleLine] = []
        for lines in byTag.values {
            for line in lines where files.contains(line.file) {
                if seen.insert(line.file + ":" + line.text).inserted { out.append(line) }
            }
        }
        return out.sorted { ($0.file, $0.text) < ($1.file, $1.text) }
    }

    func unopened(_ kind: ElementKind) -> [DefaultRuleLine] { unopened[Self.file(for: kind)] ?? [] }

    func hasRules(key: String, kind: ElementKind) -> Bool {
        let files = filesOf[Self.file(for: kind)] ?? [Self.file(for: kind)]
        let prefix = key + "="
        return byTag.contains { pair, lines in
            pair.hasPrefix(prefix) && lines.contains { files.contains($0.file) }
        }
    }

    func alreadyEmits(_ type: Int, kind: ElementKind) -> Bool {
        emitted.contains(Self.file(for: kind) + ":" + String(type, radix: 16))
    }

    /// The first rule of the file, so a new rule is reached before the general ones.
    /// - Parameter avoiding: lines the sheet rewrites, which a second substitution would not find.
    func firstRuleLine(in file: String, avoiding taken: Set<String> = []) -> String? {
        (firstRules[file] ?? []).first { !taken.contains($0) }
    }

    /// Where the style most often draws the key, else the level of the smallest features.
    func typicalResolution(forKey key: String, kind: ElementKind) -> Int {
        let known = resolutions[Self.file(for: kind) + ":" + key] ?? []
        guard !known.isEmpty else { return kind == .point ? 24 : 22 }
        var counts: [Int: Int] = [:]
        for value in known { counts[value, default: 0] += 1 }
        return counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 22
    }

    func lines(for tag: String, kind: ElementKind) -> [DefaultRuleLine]? {
        let files = filesOf[Self.file(for: kind)] ?? [Self.file(for: kind)]
        var hits = (byTag[tag] ?? []).filter { files.contains($0.file) }
        // `building=* & building!=no` draws every value. Only a fallback: a tag with its own rules
        // does not rewrite the family.
        if hits.isEmpty, let key = tag.split(separator: "=").first {
            hits = (byTag["\(key)=*"] ?? []).filter { files.contains($0.file) }
        }
        return hits.isEmpty ? nil : hits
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
