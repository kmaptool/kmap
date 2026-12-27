import Foundation

/// A description that only repeats the name.
enum RepeatedDescription {
    /// Looked at in any language of the map.
    static let nameKeys = ["name", "name:ru"] + ReadableText.lastNameKeys
    private static let keys = ["description", "description:ru", "description:en"]
    /// In a label they take the place of the kind.
    private static let labelTakers = ["brand", "operator"]

    /// Returns the number of tags dropped. `keepsKind` is for a label with the kind beside a brand.
    static func drop(from tags: inout [(String, String)], keepsKind: Bool) -> Int {
        let names = names(in: tags, keepsKind: keepsKind)
        guard !names.isEmpty else { return 0 }
        let before = tags.count
        tags.removeAll { keys.contains($0.0) && isRepeat($0.1, of: names) }
        return before - tags.count
    }

    static func isKey(_ string: String) -> Bool {
        string.utf8.first == UInt8(ascii: "d") && keys.contains(string)
    }

    /// As the rules for lines label an open way and any barrier.
    static func keepsKind(refs: [Int64], tags: [(String, String)]) -> Bool {
        refs.first != refs.last || refs.count < 2 || tags.contains { $0.0 == "barrier" }
    }

    /// What a label shows: the names, or the kind and the `ref`.
    static func shown(names: [String], kinds: [String], ref: String?) -> [TextWords] {
        let ref = TextWords(ref ?? "")
        return (names.map { TextWords($0) } + kinds.map { TextWords($0) + ref }).filter { !$0.isEmpty }
    }

    static func isRepeat(_ description: String, of shown: [TextWords]) -> Bool {
        shown.contains(where: TextWords(description).isPart)
    }

    /// Without a name the label is the kind.
    private static func names(in tags: [(String, String)], keepsKind: Bool) -> [TextWords] {
        func value(_ key: String) -> String? { tags.first { $0.0 == key }?.1 }
        guard tags.contains(where: { keys.contains($0.0) }) else { return [] }
        let names = shown(names: nameKeys.compactMap(value), kinds: [], ref: nil)
        guard names.isEmpty, keepsKind || !tags.contains(where: { labelTakers.contains($0.0) }) else { return names }
        let kinds = tags.compactMap { KindNames.russian(key: $0, value: $1) }
        return shown(names: [], kinds: kinds, ref: value("ref"))
    }
}
