import Foundation

enum HiddenRule {
    /// What a place has, not what it is.
    private static let attributeKeys: Set<String> = ["internet_access"]

    /// Without the type, and with the key deleted, or a rule below would draw a hidden shop as a
    /// generic one. Without label actions, or the name of a hidden peak would label a viewpoint
    /// there. A rule it cannot read is commented out.
    static func text(hiding rule: String, tag: String? = nil) -> String {
        guard let open = rule.range(of: "[0x") else { return "# " + rule + "  # kmap: hidden" }
        var head = String(rule[rule.startIndex..<open.lowerBound])
        while head.last == " " { head.removeLast() }
        var condition = head
        var actions: [String] = []
        if let brace = head.firstIndex(of: "{"), let close = head.lastIndex(of: "}"), brace < close {
            condition = String(head[head.startIndex..<brace])
            actions = Self.actions(in: String(head[head.index(after: brace)..<close]))
                .filter { !Self.setsLabel($0) }
        }
        while condition.last == " " { condition.removeLast() }
        // `amenity=x | barrier=x` loses both keys.
        let pairs = condition.allMatches("[A-Za-z_:]+=[A-Za-z0-9_:.-]+").map { $0.components(separatedBy: "=") }
        let wanted = tag?.components(separatedBy: "=") ?? pairs.first ?? []
        var keys = wanted.first.map { [$0] } ?? []
        if wanted.count == 2 {
            keys += pairs.filter { $0.count == 2 && $0[1] == wanted[1] }.map { $0[0] }
        }
        // Without its Wi-Fi a pizzeria is still a pizzeria.
        if let key = wanted.first, !attributeKeys.contains(key) { keys.append("cuisine") }
        for removal in keys.map({ "delete \($0)" }) where !actions.contains(removal) {
            actions.append(removal)
        }
        return condition + " {" + actions.joined(separator: "; ") + "}  # kmap: hidden"
    }

    private static func actions(in block: String) -> [String] {
        var out: [String] = []
        var current = ""
        var quote: Character?
        var depth = 0
        for c in block {
            if let open = quote {
                if c == open { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c
            } else if c == "{" {
                depth += 1
            } else if c == "}" {
                depth -= 1
            } else if c == ";", depth == 0 {
                out.append(current)
                current = ""
                continue
            }
            current.append(c)
        }
        out.append(current)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Not a tag, which a later rule may read.
    private static func setsLabel(_ statement: String) -> Bool {
        statement.hasPrefix("name ") || statement.hasPrefix("name'")
            || statement.hasPrefix("add name=") || statement.hasPrefix("set name=")
            || statement.hasPrefix("add mkgmap:label") || statement.hasPrefix("set mkgmap:label")
    }
}
