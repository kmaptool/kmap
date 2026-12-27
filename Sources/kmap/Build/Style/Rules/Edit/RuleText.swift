import Foundation

enum RuleText {
    /// The tags that the statements set.
    static func tagsSet(in text: String) -> Set<String> {
        Set(text.matches(of: #/[{;]\s*(?:add|set)\s+([\w:]+)\s*=/#).map { String($0.output.1) })
    }

    static func insertBeforeFinalize(_ block: String, into text: inout String) {
        let finalize = "<finalize>"
        let found = text.range(of: "\n" + finalize)
        insert(
            block,
            at: found.map { text.index($0.upperBound, offsetBy: -finalize.count) } ?? text.endIndex,
            in: &text
        )
    }

    /// Before all of `<finalize>`, which is made where there is none.
    static func prependToFinalize(_ block: String, in text: inout String) {
        let tag = "\n<finalize>"
        if !text.contains(tag) { text += "\n<finalize>\n" }
        guard let found = text.range(of: tag) else { return }
        let end = text[found.upperBound...].firstIndex(of: "\n").map { text.index(after: $0) } ?? text.endIndex
        insert(block, at: end, in: &text)
    }

    /// After all of `<finalize>`, which is made where there is none.
    static func appendToFinalize(_ block: String, in text: inout String) {
        if !text.contains("\n<finalize>") { text += "\n<finalize>\n" }
        insert(block, at: text.endIndex, in: &text)
    }

    /// At the start of a line, with an empty line on either side.
    static func insert(_ block: String, at index: String.Index, in text: inout String) {
        let above = text[..<index]
        var apart = ""
        if !above.isEmpty, !above.hasSuffix("\n\n") { apart = above.hasSuffix("\n") ? "\n" : "\n\n" }
        let below = index == text.endIndex ? "\n" : "\n\n"
        text.insert(contentsOf: apart + block.trimmingCharacters(in: .newlines) + below, at: index)
    }

    /// - Returns: how many were found.
    static func replace(_ edits: [(old: String, new: String)], in text: inout String) -> Int {
        var done = 0
        for (old, new) in edits where text.contains(old) {
            text = text.replacingOccurrences(of: old, with: new)
            done += 1
        }
        return done
    }

    /// From the start of its line, with a comment after it or not.
    static func replaceRule(_ old: String, with new: String, in text: inout String) -> Bool {
        var out = "", from = text.startIndex, search = text.startIndex
        while !old.isEmpty, let found = text.range(of: old, range: search..<text.endIndex) {
            search = found.upperBound
            let starts = found.lowerBound == text.startIndex || text[text.index(before: found.lowerBound)].isNewline
            let rest = text[found.upperBound...].prefix { !$0.isNewline }.drop { $0 == " " }
            guard starts, rest.isEmpty || rest.hasPrefix("#") else { continue }
            out += text[from..<found.lowerBound] + new
            from = found.upperBound
        }
        guard from > text.startIndex else { return false }
        text = out + text[from...]
        return true
    }

    /// Where the stock rule for every value of `key` starts, with its comment: drawn without
    /// `continue` and narrowed by nothing but negations and the shape of the way.
    static func catchAll(for key: String, in text: String) -> String.Index? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (number, line) in lines.enumerated() where line.hasPrefix(key + "=*") {
            // A long rule goes on over indented lines.
            var rule = String(line)
            var next = number + 1
            while !rule.contains("[0x"), next < lines.count, lines[next].first?.isWhitespace == true,
                !lines[next].trimmingCharacters(in: .whitespaces).isEmpty
            {
                rule += " " + lines[next]
                next += 1
            }
            guard let type = rule.range(of: "[0x"), let close = rule[type.lowerBound...].firstIndex(of: "]"),
                !rule[type.lowerBound..<close].contains(" continue")
            else { continue }
            // `${name}` puts braces in the block.
            var condition = String(rule[..<type.lowerBound])
            if let open = condition.firstIndex(of: "{") { condition = String(condition[..<open]) }
            let rest = condition.dropFirst(key.count + 2).trimmingCharacters(in: .whitespaces)
            if !rest.hasPrefix("|") {
                let narrowed = rest.replacingOccurrences(of: "[a-z_:]+!=[^ )]+", with: "", options: .regularExpression)
                guard !narrowed.contains("~"), !narrowed.contains("<"), !narrowed.contains(">"),
                    !narrowed.contains("!(")
                else { continue }
                let tested = narrowed.allMatches("[a-z_:]+=").map { String($0.dropLast()) }
                guard tested.allSatisfy({ $0 == key || $0 == "area" || $0 == "mkgmap:mp_created" }) else { continue }
            }
            var first = number
            while first > 0, lines[first - 1].hasPrefix("#") { first -= 1 }
            return lines[first].startIndex
        }
        return nil
    }

    /// A `#` in quotes is no comment.
    static func withoutComment(_ line: String) -> Substring {
        var quote: Character?
        for index in line.indices {
            let ch = line[index]
            if let open = quote {
                if ch == open { quote = nil }
            } else if ch == "'" || ch == "\"" {
                quote = ch
            } else if ch == "#" {
                return line[..<index]
            }
        }
        return line[...]
    }

    static func code(of line: String) -> Int? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.hasPrefix("#"), let open = trimmed.range(of: "[0x") else { return nil }
        return Int(trimmed[open.upperBound...].prefix { $0.isHexDigit }, radix: 16)
    }

    /// As a TYP names it: the type of a point without a subtype is its high byte.
    static func code(of line: String, kind: MapElementKind) -> Int? {
        code(of: line).map { kind == .point && $0 < 0x100 ? $0 << 8 : $0 }
    }

    /// A bracket in a regular expression opens no type.
    static func typeStart(of rule: String) -> String.Index? { rule.range(of: "[0x")?.lowerBound }

    static func typeToken(of rule: String) -> Substring? {
        typeStart(of: rule).map { rule[$0...].prefix { $0 != " " && $0 != "]" } }
    }

    /// Each with its type line, where that is apart.
    static func rules(in lines: [String]) -> [[String]] {
        lines.reduce(into: []) { rules, line in
            if let last = rules.last, typeToken(of: last[last.count - 1]) == nil {
                rules[rules.count - 1].append(line)
            } else {
                rules.append([line])
            }
        }
    }

    static func condition(of rule: String) -> String? {
        let first = rule.prefix { !$0.isNewline }
        let condition = first[..<(first.firstIndex(of: "{") ?? typeStart(of: String(first)) ?? first.endIndex)]
            .trimmingCharacters(in: .whitespaces)
        return condition.isEmpty ? nil : condition
    }

    /// From the start of a line. Only a rule there once can be reassigned.
    static func occurrences(of span: String, in text: String) -> Int {
        guard !span.isEmpty else { return 0 }
        var count = 0
        var search = text.startIndex
        while let found = text.range(of: span, range: search..<text.endIndex) {
            let atLineStart =
                found.lowerBound == text.startIndex
                || text[text.index(before: found.lowerBound)] == "\n"
            if atLineStart { count += 1 }
            search =
                found.lowerBound < text.endIndex
                ? text.index(after: found.lowerBound) : text.endIndex
            if search >= text.endIndex { break }
        }
        return count
    }
}
