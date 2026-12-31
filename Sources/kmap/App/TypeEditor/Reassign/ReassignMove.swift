import Foundation

/// Moves a rule to another type code.
struct ReassignMove {
    private static let noteLength = 50

    let document: StyleDocument
    let kind: MapElementKind
    let code: Int

    /// The move replaces the rule in its file, found by its text.
    /// - Returns: nil where `rule` can be moved.
    func objection(to rule: TypeRule) -> String? {
        let folder = document.style.styleDirectory ?? StyleFolders.base
        let file = folder.appendingPathComponent(kind.ruleFile)
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return t("the rule set has not been unpacked yet — run a build once")
        }
        switch RuleText.occurrences(of: rule.raw, in: text) {
        case 0:
            return t(
                "this rule is not in %@ as written — it may come from an include, which cannot be substituted",
                kind.ruleFile
            )
        case 1: return nil
        default:
            return t("this exact rule appears more than once in %@; moving it would move every copy", kind.ruleFile)
        }
    }

    /// - Returns: the refusal, if any.
    func make(_ rule: TypeRule, to target: Int) -> String? {
        let target = GarminTypeNumber.spelled(target, for: kind)
        guard GarminTypeNumber.isValid(target, for: kind) else {
            return t("not a type this kind of element can take")
        }
        guard target != code else { return t("that is the type it has already") }
        let condition = rule.condition.isEmpty ? "" : " · " + truncate(rule.condition, to: Self.noteLength)
        let reassignment = RuleReassignment(
            file: kind.ruleFile,
            raw: rule.raw,
            fromCode: code,
            toCode: target,
            note: "was \(TypeMeaning.hex(code))" + condition
        )
        do {
            try RuleReassignments.add(reassignment)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
