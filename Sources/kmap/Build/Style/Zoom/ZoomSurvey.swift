import Foundation

/// Where each family is on the ladder, read from the rules. Empty without a style on disk.
struct ZoomSurvey {
    /// The spreads before a plan moved the rules, per ladder.
    static let measuredFile = "zoom-measured.json"

    private(set) var spreads: [String: ZoomSpread] = [:]
    let rungs: ZoomRungs

    init(styleAt directory: URL, levels: LevelsProfile) {
        self.init(scanning: directory, levels: levels)
    }

    private init(scanning directory: URL, levels: LevelsProfile, recorded: [String: ZoomSpread]? = nil) {
        rungs = ZoomRungs(levels: levels.levels)
        if let recorded {
            spreads = recorded
            return
        }
        guard !rungs.isEmpty else { return }

        for file in Set(ZoomFamily.all.flatMap(\.files)).sorted() {
            guard
                let text = try? String(
                    contentsOf: directory.appendingPathComponent(file),
                    encoding: .utf8
                )
            else { continue }
            for rule in ZoomRuleScan.rules(in: text.components(separatedBy: "\n")) {
                guard
                    let family = ZoomFamily.all.first(where: {
                        $0.claims(rule.condition, in: file)
                    }),
                    let found = ZoomRuleScan.resolution(in: rule.type),
                    let rung = rungs.rung(forResolution: found.value)
                else { continue }

                var spread = spreads[family.id] ?? ZoomSpread(finest: rung, coarsest: rung, rules: 0)
                spread.finest = min(spread.finest, rung)
                spread.coarsest = max(spread.coarsest, rung)
                spread.rules += 1
                spreads[family.id] = spread
            }
        }
    }

    var isEmpty: Bool { spreads.isEmpty }

    func spread(_ family: ZoomFamily) -> ZoomSpread? { spreads[family.id] }

    static func record(_ directory: URL) {
        var all: [String: [String: ZoomSpread]] = [:]
        for levels in LevelsProfile.all { all[levels.id] = ZoomSurvey(scanning: directory, levels: levels).spreads }
        let encoder = JSONEncoder()
        // So the bytes depend only on the content.
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(all) else { return }
        try? FileTools.write(data, to: directory.appendingPathComponent(measuredFile))
    }

    /// What a plan is drawn against, whichever the last build applied.
    static func beforeAnyPlan(at directory: URL, levels: LevelsProfile) -> ZoomSurvey {
        let recorded = (try? Data(contentsOf: directory.appendingPathComponent(measuredFile)))
            .flatMap { try? JSONDecoder().decode([String: [String: ZoomSpread]].self, from: $0) }?[levels.id]
        return ZoomSurvey(scanning: directory, levels: levels, recorded: recorded)
    }

    /// 1 string, since a language with cases cannot join parts.
    func startsAt(rung: Int) -> String {
        let at = clamp(rung)
        let scale = ZoomRungs.scale(bits: rungs.bits[at]).map { "  ·  " + $0 } ?? ""
        return t("from level %d", at) + scale
    }

    func stopsAt(rung: Int) -> String {
        let at = clamp(rung)
        let scale = ZoomRungs.scale(bits: rungs.bits[at]).map { "  ·  " + $0 } ?? ""
        return t("and stops at level %d", at) + scale
    }

    /// With its rough scale where there is one.
    func rungLabel(_ rung: Int) -> String {
        let at = clamp(rung)
        guard let scale = ZoomRungs.scale(bits: rungs.bits[at]) else {
            return t("level %d", at)
        }
        return t("level %d", at) + "  ·  " + scale
    }

    private func clamp(_ rung: Int) -> Int {
        max(0, min(rungs.bits.count - 1, rung))
    }
}
