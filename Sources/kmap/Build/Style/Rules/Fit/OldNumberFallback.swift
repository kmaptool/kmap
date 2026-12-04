import Foundation

/// Puts a widened rule back on its old number where the palette does not paint the new one. Before
/// `PaletteFilter`, which would silence it.
struct OldNumberFallback {
    /// Nil for a build without a TYP: a receiver knows none of kmap's numbers.
    let palette: TypSource?

    /// - Returns: the numbers given up.
    @discardableResult
    func apply(to files: RuleFiles, log: Log) throws -> Int {
        var moved = 0
        for kind in MapElementKind.allCases {
            let painted = palette?.drawn(kind) ?? []
            let unpainted = WidenedNumber.all.filter { $0.kind == kind && !painted.contains($0.now) }
            try files.amend(kind.ruleFile) { text in
                let before = moved
                for number in unpainted where Self.giveUp(number, in: &text) { moved += 1 }
                return moved > before
            }
        }
        if moved > 0 {
            log.append(
                "\(moved) rule(s) drawn on the number they had before"
                    + " — this palette paints no picture for the newer one"
            )
        }
        return moved
    }

    /// A rule aimed at the number by hand stays. A new layer goes, as the rule below draws the
    /// object.
    private static func giveUp(_ number: WidenedNumber, in text: inout String) -> Bool {
        let now = "[\(TypeMeaning.hex(number.now)) "
        guard text.contains(now) else { return false }
        text = text.components(separatedBy: "\n").compactMap { line in
            guard line.contains(now), !line.contains(RuleReassignment.mark) else { return line }
            return number.was.map { line.replacingOccurrences(of: now, with: "[\(TypeMeaning.hex($0)) ") }
        }.joined(separator: "\n")
        return true
    }
}
