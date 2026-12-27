import Foundation

/// An action that changes the tags the next statements see.
enum TagAction {
    /// `add` leaves a tag that is there.
    case set(key: String, values: [TagTemplate], isAdd: Bool)
    case delete(key: String)
    case deleteAll

    /// The key a tag is set for.
    var made: String? {
        if case .set(let key, _, _) = self { return key }
        return nil
    }

    /// The keys that its values are made of.
    var sources: [String] {
        if case .set(_, let values, _) = self { return values.flatMap(\.keys) }
        return []
    }

    /// Of a block without its braces. Actions that change no tag, as `name`, are left out.
    static func read(_ block: String) -> [TagAction] {
        parts(of: block, at: ";").compactMap { action in
            let words = action.split(separator: " ", maxSplits: 1).map(String.init)
            if words == ["deletealltags"] { return .deleteAll }
            guard words.count == 2 else { return nil }
            switch words[0] {
            case "set", "add":
                guard let equals = words[1].firstIndex(of: "=") else { return nil }
                return .set(
                    key: words[1][..<equals].trimmingCharacters(in: .whitespaces),
                    values: parts(of: String(words[1][words[1].index(after: equals)...]), at: "|").map(
                        TagTemplate.init
                    ),
                    isAdd: words[0] == "add"
                )
            case "delete": return .delete(key: words[1])
            default: return nil
            }
        }
    }

    /// - Returns: the key whose value is another now, nil where the rules with that key need no look.
    func apply(to tags: inout [String: String]) -> String? {
        switch self {
        case .delete(let key): return tags.removeValue(forKey: key) == nil ? nil : key
        case .deleteAll:
            tags = [:]
            return nil
        case .set(let key, let values, let isAdd):
            if isAdd, tags[key] != nil { return nil }
            for template in values {
                guard let value = template.value(for: tags) else { continue }
                return tags.updateValue(value, forKey: key) == value ? nil : key
            }
            return nil
        }
    }

    /// Split outside quotes and `${...}`, whose filters have a `|` too.
    private static func parts(of text: String, at separator: Character) -> [String] {
        var quote: Character?, isReference = false, last: Character = " "
        return text.split { sign in
            defer { last = sign }
            if let open = quote {
                if sign == open { quote = nil }
            } else if isReference {
                if sign == "}" { isReference = false }
            } else if sign == "'" || sign == "\"" {
                quote = sign
            } else if sign == "{", last == "$" {
                isReference = true
            } else {
                return sign == separator
            }
            return false
        }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}
