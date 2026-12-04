import Foundation

/// Draws each family on the rungs of the plan, all its rules moved alike. After the hides, which
/// match whole rules.
struct ZoomPlanPass: RulePass {
    let plan: ZoomPlan
    let levels: LevelsProfile

    func apply(to files: RuleFiles, log: Log) throws {
        guard plan.movesAnything else { return }
        let rungs = ZoomRungs(levels: levels.levels)
        guard !rungs.isEmpty else {
            log.warn("the zoom plan was skipped: \(levels.name) has no readable rungs")
            return
        }

        let asked = ZoomFamily.all.filter { plan.window($0) != nil }
        let measured = ZoomSurvey(styleAt: files.directory, levels: levels)
        // The plan editor reads it once the rules have moved.
        ZoomSurvey.record(files.directory)

        var counts: [String: Int] = [:]
        for file in Set(asked.flatMap(\.files)).sorted() {
            guard let text = files.text(file) else { continue }
            var lines = text.components(separatedBy: "\n")
            for rule in ZoomRuleScan.rules(in: lines) {
                // Out of all families, or one in the plan could claim another's rule.
                guard let family = ZoomFamily.all.first(where: { $0.claims(rule.condition, in: file) }),
                    let window = plan.window(family), let spread = measured.spread(family),
                    let type = moved(rule.type, from: spread, to: window, on: rungs)
                else { continue }
                lines[rule.line] = lines[rule.line].replacingCharacters(in: rule.typeRange, with: type)
                counts[family.id, default: 0] += 1
            }
            lines.insert(
                "# kmap: resolutions set by the zoom plan \"\(plan.name)\""
                    + " — not a source for the hide catalogue",
                at: 0
            )
            try files.write(lines.joined(separator: "\n"), to: file)
        }
        report(counts, of: asked, to: log)
    }

    /// Nil where the type stays as it is.
    private func moved(_ type: String, from spread: ZoomSpread, to window: ZoomWindow, on rungs: ZoomRungs) -> String? {
        guard let found = ZoomRuleScan.resolution(in: type), let was = rungs.rung(forResolution: found.value)
        else { return nil }
        // By as much as the whole family, so each rule keeps its place in it.
        let start = min(
            max(was + (window.rungs.upperBound - spread.coarsest), window.rungs.lowerBound),
            window.rungs.upperBound
        )
        // Lifted to the coarsest tile, a rule for the overview would leave it.
        let keepsFloor = found.value < (rungs.bits.last ?? 0) && start == was
        let text = resolution(
            from: start,
            to: window.rungs.lowerBound,
            on: rungs,
            floor: keepsFloor ? found.value : nil,
            ceiling: found.ceiling
        )
        guard let text else { return nil }
        let out = type.replacingCharacters(in: found.range, with: text)
        return out == type ? nil : out
    }

    private func report(_ counts: [String: Int], of asked: [ZoomFamily], to log: Log) {
        for family in asked {
            guard let window = plan.window(family) else { continue }
            if let count = counts[family.id] {
                log.append(
                    "zoom plan: \(family.nameKey) — \(count) rule(s) on rung(s)"
                        + " \(window.rungs.lowerBound)–\(window.rungs.upperBound)"
                )
            } else {
                log.warn("zoom plan: \(family.nameKey) matched no rule — nothing changed")
            }
        }
    }

    /// A number alone reaches up to 24.
    private func resolution(
        from start: Int,
        to finest: Int,
        on rungs: ZoomRungs,
        floor kept: Int? = nil,
        ceiling own: Int? = nil
    ) -> String? {
        guard let floor = kept ?? rungs.resolution(atRung: start) else { return nil }
        let window = finest > 0 ? rungs.resolution(atRung: finest) : nil
        guard let top = [window, own].compactMap({ $0 }).min() else { return "\(floor)" }
        // mkgmap reads no range with the floor past the ceiling.
        return "\(min(floor, top))-\(top)"
    }
}
