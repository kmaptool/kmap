import Foundation

enum RuleCondition {
    static let openGroundOnly = "building!=*"

    /// As a rule writes it: a value with other signs is quoted. nil where it has both kinds of
    /// quote.
    static func quoted(_ pair: String) -> String? {
        guard let equals = pair.firstIndex(of: "=") else { return nil }
        let key = pair[..<equals], value = pair[pair.index(after: equals)...]
        let bare =
            !value.isEmpty
            && value.unicodeScalars.allSatisfy {
                ($0.isASCII && CharacterSet.alphanumerics.contains($0)) || "_-:.".unicodeScalars.contains($0)
            }
        // `*` in quotes would be a literal star.
        if bare || value == "*" { return pair }
        if !value.contains("\"") { return "\(key)=\"\(value)\"" }
        if !value.contains("'") { return "\(key)='\(value)'" }
        return nil
    }

    static func resolution(of text: String) -> Int? {
        guard let at = text.range(of: "resolution ") else { return nil }
        return Int(text[at.upperBound...].prefix(while: \.isNumber))
    }

    /// In `natural=cliff {name '${name}'}` the braces are no part of the value.
    static func withoutActions(_ condition: String) -> String {
        var out = ""
        var depth = 0
        for c in condition {
            if c == "{" {
                depth += 1
            } else if c == "}" {
                depth = max(0, depth - 1)
            } else if depth == 0 {
                out.append(c)
            }
        }
        return out
    }

    /// The rest of a condition narrows, not names.
    static func leadingPairs(of condition: String) -> [String] {
        var out: [String] = []
        for alternative in withoutActions(condition).split(separator: "|") {
            let head = alternative.split(separator: "&").first ?? ""
            let pair = head.trimmingCharacters(in: CharacterSet(charactersIn: " ()"))
            guard let eq = pair.firstIndex(of: "="), !pair.hasPrefix("mkgmap:") else { continue }
            let key = String(pair[..<eq])
            let value = String(pair[pair.index(after: eq)...])
            guard TagMeaning.meaningful.contains(key), !value.isEmpty,
                !value.contains("!")
            else { continue }
            // A value with a wildcard in it names nothing.
            if value.contains("*") {
                if value == "*" { out.append("\(key)=*") }
                continue
            }
            out.append("\(key)=\(value)")
        }
        return out
    }
}
