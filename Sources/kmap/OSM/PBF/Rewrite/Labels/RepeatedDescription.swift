import Foundation

/// A description that only repeats the name, which the rules of mkgmap cannot see.
enum RepeatedDescription {
    private static let nameKeys = ["name", "name:ru"]
    private static let keys = ["description", "description:ru", "description:en"]
    /// In a label they take the place of the kind.
    private static let labelTakers = ["brand", "operator"]

    /// Returns the number of tags dropped. `keepsKind` is for a label with the kind beside a brand.
    static func drop(from tags: inout [(String, String)], keepsKind: Bool) -> Int {
        let names = names(in: tags, keepsKind: keepsKind)
        guard !names.isEmpty else { return 0 }
        let before = tags.count
        tags.removeAll { isRepeat($0, $1, of: names) }
        return before - tags.count
    }

    static func isKey(_ string: String) -> Bool {
        string.utf8.first == UInt8(ascii: "d") && keys.contains(string)
    }

    /// As the rules for lines label an open way and any barrier.
    static func keepsKind(refs: [Int64], tags: [(String, String)]) -> Bool {
        refs.first != refs.last || refs.count < 2 || tags.contains { $0.0 == "barrier" }
    }

    /// Without a name the label is the kind and the ref.
    private static func names(in tags: [(String, String)], keepsKind: Bool) -> [[String]] {
        guard tags.contains(where: { keys.contains($0.0) }) else { return [] }
        let names = nameKeys.compactMap { key in tags.first { $0.0 == key }.map { words($0.1) } }
            .filter { !$0.isEmpty }
        guard names.isEmpty, keepsKind || !tags.contains(where: { labelTakers.contains($0.0) }) else { return names }
        let ref = tags.first { $0.0 == "ref" }.map { words($0.1) } ?? []
        return tags.compactMap { key, value in MakeGPI.russianLabels["\(key)=\(value)"].map { words($0) + ref } }
            .filter { !$0.isEmpty }
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    /// Whole words in a row: "Spring" of "Holy Spring", not "closed" of "Closedown Beach".
    private static func isRepeat(_ key: String, _ value: String, of names: [[String]]) -> Bool {
        guard keys.contains(key) else { return false }
        let described = words(value)
        return names.contains { name in
            name.count >= described.count
                && (0...(name.count - described.count)).contains {
                    name[$0..<($0 + described.count)].elementsEqual(described)
                }
        }
    }
}
