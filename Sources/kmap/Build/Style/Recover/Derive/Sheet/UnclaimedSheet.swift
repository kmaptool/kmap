/// The rules without a claim, as few objects tell of them or no telling tag opens them: where the
/// paint of their number is not theirs, each takes the picture that the recovered style has for it.
struct UnclaimedSheet {
    let rules: DefaultRuleBook
    let reached: ReachedRules
    let paint: TheirPaint
    var undrawn = UndrawnRules()
    let ported: [PortedCode]

    func lines(already: Set<String>) -> [String] {
        var sheet: [String] = []
        for kind in ElementKind.allCases {
            let pictures = Dictionary(
                ported.filter { $0.kind == kind.onMap }.map { ($0.ours, $0.theirs) },
                uniquingKeysWith: { first, _ in first }
            )
            // The number of a road is that of its class, which `SiblingSheet` paints.
            let opened = rules.allLines(forKind: DefaultRuleBook.file(for: kind))
                .filter { !$0.isRoad && !reached.isPainted($0, kind) }
            // One that goes on lies under the picture of the rule that ends.
            for line in opened + rules.unopened(kind)
            where !line.goesOn && !already.contains(line.text) && !undrawn.isLeftOut(line, kind) {
                guard let number = line.number, !paint.stands(number, kind), let picture = pictures[number],
                    picture != number
                else { continue }
                let isRouted = kind == .line && GarminStandard.routable(picture)
                // A road of its own would lie beside the routed one.
                guard !isRouted else { continue }
                sheet.append("@@ \(line.file)")
                sheet.append("- \(line.text)")
                if let second = line.continuation { sheet.append("- \(second)") }
                sheet +=
                    line.isRoad
                    ? SheetRuleText.keeping(line, under: [line.layered(to: picture)])
                    : SheetRuleText.keeping(line.replacement(to: picture), under: [])
            }
        }
        return sheet
    }
}
