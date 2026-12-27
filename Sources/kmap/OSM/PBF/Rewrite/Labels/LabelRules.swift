import Foundation

struct LabelRules {
    var dropsRepeatedDescriptions = false
    var cleans = false
    var keepsJoiners = false
    /// The name tags for mkgmap, the first one first. Empty leaves the names.
    var nameOrder: [String] = []
    /// The description tags for mkgmap, the first one first. Empty leaves the descriptions.
    var descriptionOrder: [String] = []
    var codePage = CodePage.westernEuropean

    var isEmpty: Bool { !dropsRepeatedDescriptions && !cleans }

    private var choosesTexts: Bool { cleans && !(nameOrder.isEmpty && descriptionOrder.isEmpty) }

    func traits(of strings: [String]) -> [StringTraits] {
        let choosesTexts = choosesTexts
        return strings.map { string in
            var traits: StringTraits = []
            if dropsRepeatedDescriptions, RepeatedDescription.isKey(string) { traits.insert(.descriptionKey) }
            if cleans, UnprintableText.isIn(string) { traits.insert(.unprintable) }
            if choosesTexts, !ReadableText.reads(string, codePage: codePage) { traits.insert(.unreadable) }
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
        guard choosesTexts, !found.isDisjoint(with: [.unprintable, .unreadable]) else { return isChanged }
        if ReadableText.choose(in: &tags, order: descriptionOrder, codePage: codePage) { isChanged = true }
        if ReadableText.choose(in: &tags, order: nameOrder, others: ReadableText.lastNameKeys, codePage: codePage) {
            tally.renamed += 1
            isChanged = true
        }
        return isChanged
    }
}
