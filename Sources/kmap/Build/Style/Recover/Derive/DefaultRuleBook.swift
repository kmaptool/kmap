import Foundation

/// The default rules by tag. A recovered meaning becomes a sheet line only by naming the exact
/// rule it replaces.
struct DefaultRuleBook {
    static let buildingKey = "building"
    static let coastline = "natural=coastline"
    static let noBuilding = "no"
    static let openGroundOnly = "building!=*"
    static let adminLevelKey = "admin_level"
    /// How a relation was assembled, not what it means.
    static let relationTypeKey = "type"

    /// The most telling first, as a source usually has several.
    static let meaningKeys: [String] = [
        "highway", "railway", "aerialway", "aeroway", "waterway", "natural", "landuse",
        "leisure", "amenity", "shop", "tourism", "historic", "military", "power",
        "man_made", "barrier", "boundary", "place", "route", "water", "wetland",
        "piste:type", "sport", "office", "craft", "emergency", "healthcare",
        "leaf_type", "public_transport", "ford", "building"
    ]
    static let meaningful = Set(meaningKeys)

    /// tag pair -> the rule lines it opens, per kind of element.
    private var byTag: [String: [Line]] = [:]
    private var filesOf: [String: Set<String>] = [:]
    /// For a rule that does not exist yet: the line it goes above, and the zooms of that kind.
    private var firstRules: [String: [String]] = [:]
    private var resolutions: [String: [Int]] = [:]
    /// Per file. No rule is moved onto a number in use.
    private var emitted: Set<String> = []

    /// The first meaning it carries.
    /// - Returns: nil where no key means anything.
    static func meaning(of tags: [String: String]) -> String? {
        for key in meaningKeys {
            if let value = tags[key], !value.isEmpty { return "\(key)=\(value)" }
        }
        return nil
    }

    /// As a rule writes it: a value with other signs is quoted. Nil where it has both kinds of
    /// quote.
    static func condition(_ pair: String) -> String? {
        guard let equals = pair.firstIndex(of: "=") else { return nil }
        let key = pair[..<equals], value = pair[pair.index(after: equals)...]
        let bare =
            !value.isEmpty
            && value.unicodeScalars.allSatisfy {
                ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "_-:.".unicodeScalars.contains($0)
            }
        // `*` in quotes would be a literal star.
        if bare || value == "*" { return pair }
        if !value.contains("\"") { return "\(key)=\"\(value)\"" }
        if !value.contains("'") { return "\(key)='\(value)'" }
        return nil
    }

    static func load(from directory: URL = StyleFolders.base) -> DefaultRuleBook {
        var book = DefaultRuleBook()
        for file in ["lines", "polygons", "points"] {
            guard
                let text = try? String(
                    contentsOf: directory.appendingPathComponent(file),
                    encoding: .utf8
                )
            else { continue }
            // With the includes, as the build reads them. A line keeps its real path, where a
            // sheet replaces it.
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

    /// 1 entry per rule, in a settled order.
    func allLines(forKind kindFile: String) -> [Line] {
        let files = filesOf[kindFile] ?? [kindFile]
        var seen = Set<String>()
        var out: [Line] = []
        for lines in byTag.values {
            for line in lines where files.contains(line.file) {
                if seen.insert(line.file + ":" + line.text).inserted { out.append(line) }
            }
        }
        return out.sorted { ($0.file, $0.text) < ($1.file, $1.text) }
    }

    func hasRules(key: String, kind: ElementDumper.Kind) -> Bool {
        let files = filesOf[Self.file(for: kind)] ?? [Self.file(for: kind)]
        let prefix = key + "="
        return byTag.contains { pair, lines in
            pair.hasPrefix(prefix) && lines.contains { files.contains($0.file) }
        }
    }

    func alreadyEmits(_ type: Int, kind: ElementDumper.Kind) -> Bool {
        emitted.contains(file(for: kind) + ":" + String(type, radix: 16))
    }

    static func file(for kind: ElementDumper.Kind) -> String {
        switch kind {
        case .point: return "points"
        case .line: return "lines"
        case .area: return "polygons"
        }
    }

    static func resolution(of text: String) -> Int? {
        guard let at = text.range(of: "resolution ") else { return nil }
        return Int(text[at.upperBound...].prefix(while: \.isNumber))
    }

    /// The first rule of the file, so a new one is reached before the general ones.
    /// - Parameter avoiding: lines the sheet rewrites, as a second substitution would not find
    /// them.
    func firstRuleLine(in file: String, avoiding taken: Set<String> = []) -> String? {
        (firstRules[file] ?? []).first { !taken.contains($0) }
    }

    /// Where the style most often draws the key, or else the level of the smallest features.
    func typicalResolution(forKey key: String, kind: ElementDumper.Kind) -> Int {
        let known = resolutions[file(for: kind) + ":" + key] ?? []
        guard !known.isEmpty else { return kind == .point ? 24 : 22 }
        var counts: [Int: Int] = [:]
        for value in known { counts[value, default: 0] += 1 }
        return counts.max { ($0.value, -$0.key) < ($1.value, -$1.key) }?.key ?? 22
    }

    func lines(for tag: String, kind: ElementDumper.Kind) -> [Line]? {
        let files = filesOf[Self.file(for: kind)] ?? [Self.file(for: kind)]
        var hits = (byTag[tag] ?? []).filter { files.contains($0.file) }
        // `building=* & building!=no` draws every value. Only a fallback: a tag with rules of its
        // own does not rewrite the family.
        if hits.isEmpty, let key = tag.split(separator: "=").first {
            hits = (byTag["\(key)=*"] ?? []).filter { files.contains($0.file) }
        }
        return hits.isEmpty ? nil : hits
    }

    /// In `natural=cliff {name '${name}'}` the braces are no part of the value.
    static func withoutActions(_ condition: String) -> String {
        var out = ""
        var depth = 0
        for c in condition {
            if c == "{" {
                depth += 1
            } else if c == "}" {
                depth = max(0, depth - 1)
            } else if depth == 0 {
                out.append(c)
            }
        }
        return out
    }

    /// The rest of a condition narrows, not names.
    static func leadingPairs(of condition: String) -> [String] {
        var out: [String] = []
        for alternative in withoutActions(condition).split(separator: "|") {
            let head = alternative.split(separator: "&").first ?? ""
            let pair = head.trimmingCharacters(in: CharacterSet(charactersIn: " ()"))
            guard let eq = pair.firstIndex(of: "="), !pair.hasPrefix("mkgmap:") else { continue }
            let key = String(pair[..<eq])
            let value = String(pair[pair.index(after: eq)...])
            guard meaningful.contains(key), !value.isEmpty,
                !value.contains("!")
            else { continue }
            // A value with a wildcard in it names nothing.
            if value.contains("*") {
                if value == "*" { out.append("\(key)=*") }
                continue
            }
            out.append("\(key)=\(value)")
        }
        return out
    }

    /// - Parameter file: the including file, whose kind the code is emitted as.
    private mutating func read(name: String, kindFile file: String, text: String) {
        filesOf[file, default: []].insert(name)
        // With the rules whose type is on its own line.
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
            guard let open = trimmed.firstIndex(of: "[") else {
                pendingCondition = trimmed.contains("=") ? trimmed : nil
                continue
            }
            // A type line may open with actions, which are no condition.
            let before = Self.withoutActions(String(trimmed[..<open]))
                .trimmingCharacters(in: .whitespaces)
            let onItsOwn = before.isEmpty
            let condition = onItsOwn ? (pendingCondition ?? "") : String(trimmed[..<open])
            pendingCondition = nil
            guard condition.contains("=") else { continue }
            // The condition has to be the only line of its kind, for a substitution to name 1
            // rule.
            if onItsOwn, seen[condition] != 1 { continue }
            guard
                let line = onItsOwn
                    ? Line(file: name, text: condition, continuation: raw)
                    : Line(file: name, text: trimmed)
            else { continue }
            // By the leading tag pair: `landuse=forest | landuse=wood` is under both.
            emitted.insert(file + ":" + line.code)
            if name == file, (firstRules[file]?.count ?? 0) < 64 {
                firstRules[file, default: []].append(line.text)
            }
            let resolution = Self.resolution(of: onItsOwn ? trimmed : line.text)
            for pair in Self.leadingPairs(of: condition) {
                byTag[pair, default: []].append(line)
                if let resolution, let key = pair.split(separator: "=").first {
                    resolutions[file + ":" + key, default: []].append(resolution)
                }
            }
        }
    }

    private func file(for kind: ElementDumper.Kind) -> String { Self.file(for: kind) }
}
