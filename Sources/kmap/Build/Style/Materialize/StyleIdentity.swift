import Foundation

/// All a rule set depends on, as its marker. Another one means the rules are made again.
enum StyleIdentity {
    /// Raised when the rules change.
    private static let rulesVersion = "106"

    static func base(_ choices: StyleChoices) -> String {
        marker(choices, fittedToLadder: choices.zoom.plan.movesAnything)
    }

    /// The bands of a sheet are fitted to the zoom levels.
    static func recovered(_ choices: StyleChoices, sheet: String) -> String {
        marker(choices, fittedToLadder: true) + "+sheet-\(TypLibrary.fingerprint(Data(sheet.utf8)))"
    }

    /// Plans with the same windows make the same rules.
    static func zoom(_ plan: ZoomPlan) -> String {
        guard plan.movesAnything else { return "" }
        return "+zoom-"
            + plan.windows.sorted { $0.key < $1.key }
            .map { "\($0.key)\($0.value.rungs.lowerBound)-\($0.value.rungs.upperBound)" }
            .joined(separator: ",")
    }

    private static func marker(_ choices: StyleChoices, fittedToLadder: Bool) -> String {
        rulesVersion + "+kmap-\(Version.number)"
            + (choices.descriptions == .off ? "" : "+desc-\(choices.descriptions.rawValue)")
            + zoom(choices.zoom.plan)
            + (fittedToLadder ? "+lv-\(choices.zoom.levels.id)" : "")
            + (choices.cyrillic ? "+ru" : "")
            + (choices.hidden.isEmpty ? "" : "+hide-" + choices.hidden.sorted().joined(separator: "-"))
            + RuleReassignments.fingerprint()
    }
}
