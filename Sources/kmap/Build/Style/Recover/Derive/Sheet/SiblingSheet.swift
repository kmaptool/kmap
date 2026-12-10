import Foundation

/// Lines for the rules the evidence never reached but whose code it painted.
struct SiblingSheet {
    let rules: DefaultRuleBook
    let ladders: [String: [SheetStroke]]

    /// A rule closing on a code with a known ladder gets it, banded the same: the paint belongs to
    /// the code, and a roundabout under `junction=roundabout` is a trunk road.
    func lines(already: Set<String>) -> [String] {
        var sheet: [String] = []
        for kind in [ElementKind.line, .area, .point] {
            let file = DefaultRuleBook.file(for: kind)
            for line in rules.allLines(forKind: file) {
                // A rule over 2 lines takes no strokes: a stroke is 1 line and would lose the
                // condition.
                guard !line.isSplit, !already.contains(line.text),
                    let ladder = ladders[line.file + ":" + line.code],
                    !ladder.isEmpty
                else { continue }
                guard !ladder.contains(where: { line.emits($0.type) }) else { continue }
                let paint = ladder.filter { !GarminStandard.routable($0.type) }
                guard !paint.isEmpty else { continue }
                sheet.append("@@ \(line.file)")
                sheet.append("- \(line.text)")
                if let second = line.continuation { sheet.append("- \(second)") }
                let strokes = paint.map {
                    SheetRuleText.banded(line, to: $0.type, resolutions: $0.resolutions)
                }
                sheet.append(contentsOf: SheetRuleText.keeping(line, under: strokes))
            }
        }
        return sheet
    }
}
