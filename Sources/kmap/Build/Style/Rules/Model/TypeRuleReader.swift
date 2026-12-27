import Foundation

enum TypeRuleReader {
    static func rules(in text: String, includeRoot: URL) -> [Int: [TypeRule]] {
        var table: [Int: [TypeRule]] = [:]
        collect(text: text, into: &table, includeRoot: includeRoot, depth: 0)
        return table
    }

    /// Those of the file alone, in order.
    static func rules(in text: String) -> [TypeRule] {
        var table: [Int: [TypeRule]] = [:]
        collect(text: text, into: &table, includeRoot: nil, depth: 0)
        return table.values.joined().sorted { $0.line < $1.line }
    }

    /// - Parameter includeRoot: nil where includes are not followed.
    private static func collect(
        text: String,
        into table: inout [Int: [TypeRule]],
        includeRoot: URL?,
        depth: Int
    ) {
        // `<finalize>` emits no types of its own.
        let body = text.components(separatedBy: "\n<finalize>").first ?? text
        let lines = body.components(separatedBy: "\n")

        var pendingCondition = ""
        var ruleStart: Int?

        for index in lines.indices {
            let line = lines[index].trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.hasPrefix("include ") {
                guard let includeRoot, depth < 4 else { continue }
                followInclude(line, root: includeRoot, into: &table, depth: depth)
                continue
            }

            guard let bracket = firstTypeBracket(in: line) else {
                let text = RuleText.withoutComment(line).trimmingCharacters(in: .whitespaces)
                if looksLikeCondition(text) {
                    if continues(pendingCondition) {
                        pendingCondition += " " + text
                    } else {
                        pendingCondition = text
                        ruleStart = index
                    }
                }
                continue
            }

            let head = RuleText.withoutComment(String(line[..<bracket.range]))
                .trimmingCharacters(in: .whitespaces)
            // It goes on from the line above.
            let condition: String
            if !looksLikeCondition(head) {
                condition = pendingCondition
            } else if continues(pendingCondition) {
                condition = pendingCondition + " " + head
            } else {
                condition = head
                ruleStart = index
            }

            if !condition.isEmpty {
                let first = min(ruleStart ?? index, index)
                let raw = lines[first...index].joined(separator: "\n")
                table[bracket.code, default: []].append(
                    TypeRule(condition: condition, tail: bracket.tail, raw: raw, line: first)
                )
            }
            pendingCondition = ""
            ruleStart = nil
        }
    }

    private static func followInclude(
        _ line: String,
        root: URL,
        into table: inout [Int: [TypeRule]],
        depth: Int
    ) {
        guard let open = line.firstIndex(of: "'"),
            let close = line.lastIndex(of: "'"), open < close
        else { return }
        let name = String(line[line.index(after: open)..<close])
        let url = root.appendingPathComponent(name)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        collect(text: text, into: &table, includeRoot: root, depth: depth + 1)
    }

    /// - Returns: its code, where it stands, and what follows the code in it.
    private static func firstTypeBracket(
        in line: String
    ) -> (code: Int, range: String.Index, tail: String)? {
        var search = line.startIndex
        while let open = line[search...].firstIndex(of: "[") {
            let after = line.index(after: open)
            let rest = line[after...]
            if rest.hasPrefix("0x") || rest.hasPrefix("0X") {
                let digits = rest.dropFirst(2).prefix { $0.isHexDigit }
                if !digits.isEmpty, let code = Int(digits, radix: 16) {
                    let afterCode = rest.dropFirst(2 + digits.count)
                    let closing = afterCode.firstIndex(of: "]") ?? afterCode.endIndex
                    let tail = afterCode[afterCode.startIndex..<closing]
                        .trimmingCharacters(in: .whitespaces)
                    return (code, open, tail)
                }
            }
            guard after < line.endIndex else { return nil }
            search = after
        }
        return nil
    }

    private static func continues(_ condition: String) -> Bool {
        condition.hasSuffix("|") || condition.hasSuffix("&")
    }

    private static func looksLikeCondition(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        // It goes on from the line above.
        if text.hasPrefix("{") { return false }
        return text.contains("=") || text.contains("(")
    }
}
