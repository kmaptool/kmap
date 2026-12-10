import Foundation

struct SilencedSheet {
    let claims: RuleClaims
    let claimed: [String: ClaimedRule]
    let witnessedSlots: Set<String>
    let typDefined: [ElementKind: Set<Int>]
    let rules: DefaultRuleBook

    /// Silences a rule their style would repaint into a lie, barracks over every field: only where
    /// their TYP does not paint the code or uses it for other meanings, their map never drew the
    /// rule, no claim re-aimed it, and it carries no routing.
    func lines() -> [String] {
        // Without a TYP nothing is silenced, or the map would be empty.
        guard !typDefined.isEmpty else { return [] }
        var sheet: [String] = []
        for kind in [ElementKind.line, .area, .point] {
            let file = DefaultRuleBook.file(for: kind)
            for line in rules.allLines(forKind: file) {
                guard claimed[line.file + ":" + line.text] == nil,
                    !witnessedSlots.contains("\(kind.rawValue):\(line.file):\(line.text)"),
                    let type = Int(line.code, radix: 16)
                else { continue }
                guard !line.text.contains("road_class=") else { continue }
                guard
                    !StyleRecovery.generated.contains(
                        Evidence.key(kind, type).uppercased()
                    )
                else { continue }
                // A point code below 0x100 is a bare type; the TYP folds the subtype in.
                let painted = kind == .point && type < 0x100 ? type << 8 : type
                let verdict = claims.verdicts[DeriveKeys.code(kind, type)]
                // Their TYP not painting the number settles it. Where they paint it, only their
                // witnesses can say it belongs; with none either way their paint stands.
                if typDefined[kind]?.contains(painted) == true, verdict?.agrees != false {
                    continue
                }
                sheet.append("@@ \(line.file)")
                sheet.append(
                    String(
                        format: "# their map draws 0x%02x as %@ — silenced,"
                            + " so their look stays honest",
                        type,
                        verdict?.meaning ?? "nothing at all"
                    )
                )
                sheet.append("- \(line.text)")
                if let second = line.continuation { sheet.append("- \(second)") }
            }
        }
        return sheet
    }
}
