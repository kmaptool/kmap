import Foundation

/// Chooses the footer hints that fit a width.
enum HintFit {
    /// Between a key and its label.
    static let gap = 1
    /// Between 2 hints.
    static let spacing = 3

    /// The last 2 hints of a screen are those of saving and leaving.
    private static let keptAtTheEnd = 2
    private static let ellipsis = Hint(key: "", label: "…")

    /// Nil where they do not fit.
    static func whole(_ hints: [Hint], into room: Int) -> [Hint]? { width(of: hints) <= room ? hints : nil }

    /// Hints are dropped from the right, except the last 2, with an ellipsis in their place. Enter
    /// and Esc go last, Enter first.
    static func shortened(_ hints: [Hint], into room: Int) -> [Hint] {
        if let whole = whole(hints, into: room) { return whole }
        var shown = hints
        var gapAt: Int?
        for spared: Set<String> in [[Glyph.enter, "esc"], ["esc"], []] {
            while width(of: shown + [ellipsis]) > room,
                let at = shown.indices.dropLast(keptAtTheEnd).last(where: { !spared.contains(shown[$0].key) })
            {
                shown.remove(at: at)
                gapAt = min(gapAt ?? at, at)
            }
        }
        if let gapAt { shown.insert(ellipsis, at: gapAt) }
        return shown
    }

    private static func width(of hints: [Hint]) -> Int {
        hints.reduce(0) { $0 + width(of: $1) } + spacing * max(0, hints.count - 1)
    }

    private static func width(of hint: Hint) -> Int {
        (hint.key.isEmpty ? 0 : Text.cellWidth(hint.key) + gap) + Text.cellWidth(hint.label)
    }
}
