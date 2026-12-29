import Foundation

/// The default rules by tag. A recovered meaning becomes a sheet line only by naming the exact
/// rule it replaces.
struct DefaultRuleBook {
    let byTag: [String: [DefaultRuleLine]]
    /// Rules that no telling tag opens, by kind of file.
    let unopened: [String: [DefaultRuleLine]]
    let filesOf: [String: Set<String>]
    /// For a new rule: the line it goes above, and the zooms of that kind.
    let firstRules: [String: [String]]
    let resolutions: [String: [Int]]
    let absent: AbsentTags
    /// Per file: no rule is moved onto a number in use.
    let emitted: Set<String>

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
}
