import Foundation

struct ZoomRuleScan {
    static func rules(in lines: [String]) -> [ZoomRule] {
        var out: [ZoomRule] = []
        var pending: String?

        for (i, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                // mkgmap allows neither inside a rule.
                pending = nil
                continue
            }
            guard let open = RuleText.typeStart(of: line),
                let close = line[open...].firstIndex(of: "]")
            else {
                // An `include`, `<finalize>` or actions alone are no condition.
                pending =
                    trimmed.hasSuffix(";") || trimmed.hasPrefix("<")
                        || trimmed.hasPrefix("include") ? nil : line
                continue
            }
            var ahead = String(line[line.startIndex..<open]).trimmingCharacters(in: .whitespaces)
            if ahead.hasPrefix("{") { ahead = "" }
            let condition = ahead.isEmpty ? (pending ?? "") : ahead
            pending = nil
            guard !condition.isEmpty else { continue }
            out.append(
                ZoomRule(
                    line: i,
                    condition: condition,
                    type: String(line[open...close]),
                    typeRange: open..<line.index(after: close)
                )
            )
        }
        return out
    }

    /// Other options may follow it.
    static func resolution(in type: String) -> (value: Int, ceiling: Int?, range: Range<String.Index>)? {
        guard let at = type.range(of: "resolution ") else { return nil }
        let rest = type[at.upperBound...]
        let digits = rest.prefix { $0.isNumber }
        guard !digits.isEmpty, let value = Int(digits) else { return nil }
        var end = type.index(at.upperBound, offsetBy: digits.count)
        var ceiling: Int?
        if end < type.endIndex, type[end] == "-" {
            let more = type[type.index(after: end)...].prefix { $0.isNumber }
            if let top = Int(more) {
                ceiling = top
                end = type.index(end, offsetBy: 1 + more.count)
            }
        }
        return (value, ceiling, at.upperBound..<end)
    }
}
