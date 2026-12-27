import Foundation

/// Puts the entries of a sheet into the rules. A rule is found by its whole text, or else by
/// condition and type, as a build can have another label or zoom there.
struct SubstitutionApply {
    private static let hiddenMark = "# kmap: hidden"

    let entries: [SubstitutionEntry]

    /// - Parameter mark: written after each type of the sheet, to distinguish it from kmap's own.
    init(_ sheet: String, marking mark: String? = nil) {
        entries = SubstitutionSheet.parse(sheet).map { entry in
            guard let mark else { return entry }
            let new = entry.new.map { RuleText.typeToken(of: $0) == nil ? $0 : "\($0)  \(mark)" }
            return SubstitutionEntry(file: entry.file, old: entry.old, new: new)
        }
    }

    func apply(to files: RuleFiles) throws -> SubstitutionOutcome {
        var outcome = SubstitutionOutcome()
        var texts: [String: String] = [:]
        for entry in entries {
            guard var text = texts[entry.file] ?? (entry.file.isEmpty ? nil : files.text(entry.file)) else {
                outcome.missed.append(Self.name(of: entry))
                continue
            }
            let old = entry.old.joined(separator: "\n"), new = entry.new.joined(separator: "\n")
            if RuleText.replaceRule(old, with: new, in: &text) {
                outcome.applied += 1
            } else if Self.isHidden(old, in: text) {
                outcome.hidden += 1
            } else if RuleRetyping.apply(old: entry.old, new: new.isEmpty ? [] : entry.new, to: &text) {
                outcome.applied += 1
            } else {
                outcome.missed.append(Self.name(of: entry))
            }
            texts[entry.file] = text
        }
        for (file, text) in texts { try files.write(text, to: file) }
        return outcome
    }

    /// The rule itself, not a comment or a rule that quotes it.
    static func isHidden(_ old: String, in text: String) -> Bool {
        let rule = old.components(separatedBy: "\n")
        let condition = bare(rule[0])
        guard !condition.isEmpty else { return false }
        let lines = text.components(separatedBy: "\n")
        return lines.indices.contains { at in
            let line = lines[at].drop { $0 == "#" || $0.isWhitespace }.components(separatedBy: "# kmap:")[0]
            return bare(line) == condition
                && lines[at..<min(lines.count, at + rule.count)].contains { $0.contains(hiddenMark) }
        }
    }

    private static func name(of entry: SubstitutionEntry) -> String {
        let rule = truncate(entry.old.joined(separator: "\n"), to: 60)
        return entry.file.isEmpty ? rule : "\(entry.file): \(rule)"
    }

    private static func bare(_ line: String) -> String {
        JavaPattern.withoutStems(
            line.components(separatedBy: " [0x")[0].components(separatedBy: "{")[0].trimmingCharacters(in: .whitespaces)
        )
    }
}
