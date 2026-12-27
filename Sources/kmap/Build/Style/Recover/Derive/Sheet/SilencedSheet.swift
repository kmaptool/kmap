import Foundation

struct SilencedSheet {
    let claims: RuleClaims
    let reached: ReachedRules
    let typDefined: [ElementKind: Set<Int>]
    var undrawn = UndrawnRules()
    /// What each code of theirs was seen drawing.
    var readings: [String: CodeReading] = [:]
    var numbers = NumberLevels()
    var witnesses = RuleWitnesses()
    let rules: DefaultRuleBook

    /// Silences a rule that their style would draw wrong, as barracks over every field: only where
    /// their TYP does not paint the code or uses it for other meanings, their map never drew the
    /// rule, and no claim re-aimed it. Also a rule whose objects their map leaves out, and one by
    /// no telling tag, as Wi-Fi, whose objects have other numbers there.
    /// - Parameter sheet: what is written so far.
    func lines(after sheet: [String] = [], already: Set<String> = []) -> [String] {
        // Without a TYP nothing is silenced, or the map would be empty.
        guard !typDefined.isEmpty else { return [] }
        let paint = TheirPaint(typDefined: typDefined, verdicts: claims.verdicts), roads = roads(in: sheet)
        var sheet: [String] = []
        for kind in [ElementKind.line, .area, .point] {
            let opened = rules.allLines(forKind: DefaultRuleBook.file(for: kind)), unopened = rules.unopened(kind)
            for (at, line) in (opened + unopened).enumerated() {
                guard !line.isRoad, !already.contains(line.text), let type = line.number,
                    !StyleRecovery.isGenerated(kind, type)
                else { continue }
                let key = DeriveKeys.code(kind, type), verdict = claims.verdicts[key]
                let road = kind == .line ? RuleText.condition(of: line.text).flatMap { roads[$0] } : nil
                if undrawn.contains(line, kind) {
                    sheet += silencing(
                        line,
                        kind,
                        type,
                        sparing: undrawn.drawnOtherwise(by: line, kind),
                        road: road.map { _ in RoadLook([]) }
                    )
                } else if at < opened.count {
                    guard !reached.contains(line, kind), !paint.stands(type, kind) else { continue }
                    sheet += silencing(line, kind, type, drawn: verdict?.meaning, road: road)
                } else if paint.covers(type, kind) ? witnesses.isForeign(line, kind) : readings[key] == nil {
                    sheet += silencing(line, kind, type, drawn: verdict?.meaning, road: road)
                }
            }
        }
        return sheet
    }

    /// What is not drawn must not reach the general rules below: its rule stays and draws nowhere.
    /// The rest is not known and goes to the general rule. A rule that goes on stays for its actions.
    /// - Parameters:
    ///   - spared: what an undrawn rule leaves to the rules below, nil for one of the rest.
    ///   - road: the road that the object is already. It would be 2 roads by a rule below.
    private func silencing(
        _ line: DefaultRuleLine,
        _ kind: ElementKind,
        _ type: Int,
        drawn: String? = nil,
        sparing spared: [String]? = nil,
        road: RoadLook?
    ) -> [String] {
        let rule = line.continuation.map { [line.text, $0] } ?? [line.text]
        let silent: [String]
        var done: String?
        if let road {
            let further = road.further(line) { numbers.empty(kind, $0) }
            if !further.isEmpty { done = "is set to the number of the road" }
            silent = further.isEmpty ? SheetRuleText.nowhere(rule) : further
        } else if line.goesOn {
            silent = SheetRuleText.hidden(rule, of: line, kind)
        } else {
            let left = spared.map { line.narrowed(by: $0.compactMap(RuleCondition.without)) }
            silent = left.map { SheetRuleText.hidden($0, of: line, kind) } ?? []
        }
        let number = String(format: "0x%02x", type)
        let found = drawn.map { "draws \(number) as \($0)" } ?? "does not draw \(number)"
        let result = done ?? (silent.isEmpty ? "is left out" : "is set to draw nothing")
        return ["@@ \(line.file)", "# the source map \(found); the rule \(result)"]
            + rule.map { "- \($0)" } + silent.map { "+ \($0)" }
    }

    /// By the condition, the roads that go on. One that is left out shows nothing further out.
    private func roads(in sheet: [String]) -> [String: RoadLook] {
        let written = RoadLook.entries(of: sheet), file = DefaultRuleBook.file(for: .line)
        var roads: [String: RoadLook] = [:]
        for line in rules.allLines(forKind: file) + rules.unopened(.line) where line.isRoad && line.goesOn {
            guard let condition = RuleText.condition(of: line.text) else { continue }
            let own = line.continuation.map { [line.text, $0] } ?? [line.text]
            roads[condition] = RoadLook(undrawn.isLeftOut(line, .line) ? [] : written[line.text] ?? [own])
        }
        return roads
    }
}
