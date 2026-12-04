import Foundation

enum ConditionTags {
    private static let syntheticPrefixes = ["mkgmap:", "kmap:", "addr:"]

    private static let qualifyingKeys: Set<String> = [
        "name", "ref", "area", "oneway",
        "access", "layer", "tunnel", "bridge"
    ]

    /// Without negations. A wildcard stays only where nothing concrete is named.
    static func distilled(from conditions: [String]) -> [String] {
        var out: [String] = []
        var seen = Set<String>()

        func add(_ pair: String) {
            if seen.insert(pair).inserted { out.append(pair) }
        }

        for condition in conditions {
            var concrete: [String] = []
            var wildcards: [String] = []

            for token in tokens(in: condition) {
                guard let eq = token.firstIndex(of: "=") else { continue }
                let key = String(token[token.startIndex..<eq])
                let value = String(token[token.index(after: eq)...])
                guard !key.isEmpty, !value.isEmpty else { continue }
                guard !syntheticPrefixes.contains(where: { key.hasPrefix($0) }) else { continue }
                guard !qualifyingKeys.contains(key) else { continue }
                if value == "*" { wildcards.append("\(key)=*") } else { concrete.append("\(key)=\(value)") }
            }
            (concrete.isEmpty ? wildcards : concrete).forEach(add)
        }
        return out
    }

    /// Tags that stand alone but for negations and `qualifyingKeys`. Both of `a=x | b=y`, and none
    /// of `a=x & b=y`.
    static func plain(of condition: String) -> [String] {
        var alternatives: [String] = []
        var current = ""
        var depth = 0
        var braces = 0
        for ch in condition {
            switch ch {
            case "{": braces += 1
            case "}": braces = max(0, braces - 1)
            case "(" where braces == 0:
                depth += 1
                current.append(ch)
            case ")" where braces == 0:
                depth -= 1
                current.append(ch)
            case "|" where braces == 0 && depth == 0:
                alternatives.append(current)
                current = ""
            default: if braces == 0 { current.append(ch) }
            }
        }
        alternatives.append(current)
        return alternatives.compactMap { alternative in
            let named = tokens(in: alternative).filter { token in
                guard let eq = token.firstIndex(of: "="), eq != token.startIndex,
                    token[token.index(before: eq)] != "!", !token.contains("~")
                else { return false }
                let key = String(token[..<eq])
                return !syntheticPrefixes.contains(where: { key.hasPrefix($0) }) && !qualifyingKeys.contains(key)
            }
            return named.count == 1 ? named[0].replacingOccurrences(of: " ", with: "") : nil
        }
    }

    /// Not those in an action block or in quotes.
    private static func tokens(in condition: String) -> [String] {
        var out: [String] = []
        var current = ""
        var quote: Character? = nil
        var braces = 0

        func flush() {
            let t = current.trimmingCharacters(in: CharacterSet(charactersIn: " \t()!"))
            if !t.isEmpty { out.append(t) }
            current = ""
        }

        for ch in condition {
            if let q = quote {
                if ch == q { quote = nil }
                continue
            }
            switch ch {
            case "'", "\"": quote = ch
            case "{": braces += 1
            case "}": if braces > 0 { braces -= 1 }
            default:
                guard braces == 0 else { continue }
                if ch == "&" || ch == "|" {
                    flush()
                } else {
                    current.append(ch)
                }
            }
        }
        flush()

        // A negation, or a call as `is_closed()=false`.
        return out.filter {
            !$0.contains("!=") && !$0.contains("<") && !$0.contains(">")
                && !$0.contains("(") && !$0.contains(")")
        }
    }
}
