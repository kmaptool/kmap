/// The rules that the evidence tells of.
struct ReachedRules {
    /// By file and text.
    let claimed: [String: ClaimedRule]
    let witnessed: WitnessedRules

    /// Claimed by a code, or seen drawn with any.
    func contains(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        isClaimed(line) || witnessed.drawn.contains(WitnessedRules.key(line, kind))
    }

    /// Claimed by a code, or seen drawn with its own number.
    func isPainted(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        isClaimed(line) || witnessed.withOwnNumber.contains(WitnessedRules.key(line, kind))
    }

    private func isClaimed(_ line: DefaultRuleLine) -> Bool { claimed[line.file + ":" + line.text] != nil }
}
