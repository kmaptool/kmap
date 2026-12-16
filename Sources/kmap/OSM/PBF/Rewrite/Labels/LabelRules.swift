import Foundation

struct LabelRules {
    var dropsRepeatedDescriptions = false
    var cleans = false
    var keepsJoiners = false
    /// The name tags for mkgmap, the first one first. Empty leaves the names.
    var nameOrder: [String] = []
    var codePage = CodePage.westernEuropean

    var isEmpty: Bool { !dropsRepeatedDescriptions && !cleans }

    private var renames: Bool { cleans && !nameOrder.isEmpty }

    func traits(of strings: [String]) -> [StringTraits] {
        let renames = renames
        return strings.map { string in
            var traits: StringTraits = []
            if dropsRepeatedDescriptions, RepeatedDescription.isKey(string) { traits.insert(.descriptionKey) }
            if cleans, UnprintableText.isIn(string) { traits.insert(.unprintable) }
            if renames, !ReadableName.reads(string, codePage: codePage) { traits.insert(.unreadable) }
            return traits
        }
    }

    /// Returns whether the tags were changed.
    func apply(
        to tags: inout [(String, String)],
        _ found: StringTraits,
        keepsKind: Bool,
        _ tally: inout RewriteTally
    ) -> Bool {
        var isChanged = false
        if found.contains(.descriptionKey) {
            let dropped = RepeatedDescription.drop(from: &tags, keepsKind: keepsKind)
            tally.droppedDescriptions += dropped
            isChanged = dropped > 0
        }
        if found.contains(.unprintable) {
            isChanged = UnprintableText.drop(from: &tags, keepingJoiners: keepsJoiners) || isChanged
        }
        if renames, !found.isDisjoint(with: [.unprintable, .unreadable]),
            ReadableName.choose(in: &tags, order: nameOrder, codePage: codePage)
        {
            tally.renamed += 1
            isChanged = true
        }
        return isChanged
    }
}
