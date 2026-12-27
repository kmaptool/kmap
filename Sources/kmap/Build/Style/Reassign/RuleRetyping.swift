import Foundation

/// Changes the type of a rule found by its condition and type: deleted, moved, or kept with
/// strokes above it. The words of a note in the condition may be in another language.
enum RuleRetyping {
    static func apply(old: [String], new: [String], to text: inout String) -> Bool {
        guard let quoted = RuleText.typeToken(of: old.joined(separator: "\n")),
            let condition = RuleText.condition(of: old[0])
        else { return false }
        var lines = text.components(separatedBy: "\n")
        guard
            let (type, first, last) = ([quoted] + moved(quoted)).lazy
                .compactMap({ type in find(condition, type: type, in: lines).map { (type, $0.first, $0.last) } }).first
        else { return false }
        let here = RuleText.condition(of: lines[first]) ?? condition
        let resolution = lines[last].range(of: "resolution [0-9-]+", options: .regularExpression)
            .map { String(lines[last][$0]) }
        let rules = RuleText.rules(in: new)
        let line = DefaultRuleLine(file: "", rule: old)
        var out: [String] = []
        for (at, rule) in rules.enumerated() {
            let asks = RuleText.condition(of: rule[0]) ?? condition
            if at < rules.count - 1, asks == condition {
                // The rule ends the object's way, so the strokes go above it.
                out += rule.map { stroke($0.replacingOccurrences(of: condition, with: here), at: resolution) }
                continue
            }
            // 1 of the rules that the alternatives are split between.
            guard let wanted = asks == condition ? here : line?.narrowed(as: asks, in: here),
                let closing = rule.last,
                let newType = RuleText.typeToken(of: closing)
            else { return false }
            var copy = Array(lines[first...last])
            copy[0] = copy[0].replacingOccurrences(of: here, with: wanted)
            let last = copy.count - 1
            copy[last] = goingOn(copy[last].replacingOccurrences(of: String(type), with: String(newType)), as: closing)
            if let pinned = pinned(copy[last], to: ZoomBand(of: closing), from: old[old.count - 1]) {
                copy[last] = closer(pinned, as: closing, from: old[old.count - 1])
            } else {
                copy = SheetRuleText.nowhere(copy)
            }
            if let mark = mark(of: closing) { copy[last] += "  " + mark }
            out += copy
        }
        lines.replaceSubrange(first...last, with: out)
        text = lines.joined(separator: "\n")
        return true
    }

    /// Without the name, which the rule below sets in the language of the map. At the resolution
    /// of the rule unless it has a band.
    static func stroke(_ line: String, at resolution: String?) -> String {
        // Not by pattern: `${name}` puts a closing brace inside the block.
        var out = line
        if let open = out.firstIndex(of: "{"),
            let close = out[open..<(RuleText.typeStart(of: out) ?? out.endIndex)].lastIndex(of: "}")
        {
            let block = open...close
            let kept = out[block].dropFirst().dropLast()
                .split(separator: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter {
                    !$0.hasPrefix("name ") && !$0.hasPrefix("add name")
                        && !$0.hasPrefix("set name")
                }
            out = out.replacingCharacters(
                in: block,
                with: kept.isEmpty ? "" : "{" + kept.joined(separator: "; ") + "}"
            )
            while out.contains("  ") {
                out = out.replacingOccurrences(of: "  ", with: " ")
            }
        }
        guard let resolution, ZoomBand(of: out) == nil else { return out }
        return out.replacingOccurrences(
            of: "resolution [0-9-]+",
            with: resolution,
            options: .regularExpression
        )
    }

    /// Other strokes draw the zooms outside the band. No coarser than it is drawn now, unless the
    /// entry moves the rule further out than it was. Nil where no zoom is left.
    static func pinned(_ line: String, to band: ZoomBand?, from old: String) -> String? {
        guard var band, let quoted = zooms(of: old), let now = zooms(of: line) else { return line }
        // What the entry leaves alone stays as it is, and what it cuts may be cut here already.
        guard band != quoted else { return line }
        if band.low == quoted.low { band.low = now.low }
        if band.high == quoted.high { band.high = now.high }
        if band.high < quoted.high { band.high = min(band.high, now.high) }
        if quoted.low <= band.high { band.low = max(band.low, now.low) }
        return band.low <= band.high
            ? line.replacingOccurrences(of: "resolution [0-9-]+", with: band.text, options: .regularExpression) : nil
    }

    /// Where the entry moves the rule closer, up to a zoom that nothing is drawn at. No coarser
    /// than it is drawn now.
    static func closer(_ line: String, as closing: String, from old: String) -> String {
        guard ZoomBand(of: closing) == nil, let wanted = lowest(of: closing), let quoted = lowest(of: old),
            wanted > quoted, let now = lowest(of: line), wanted > now
        else { return line }
        if var band = ZoomBand(of: line), wanted <= band.high {
            band.low = wanted
            return band.replacing(in: line)
        }
        return line.replacingOccurrences(
            of: "resolution [0-9-]+",
            with: "resolution \(wanted)",
            options: .regularExpression
        )
    }

    /// With the `continue` of the entry.
    private static func goingOn(_ line: String, as closing: String) -> String {
        guard DefaultRuleLine(file: "", text: closing)?.goesOn == true,
            DefaultRuleLine(file: "", text: line)?.goesOn == false, let end = line.lastIndex(of: "]")
        else { return line }
        return line.replacingCharacters(in: end..<end, with: " continue")
    }

    /// The note on who chose the number.
    private static func mark(of line: String) -> Substring? {
        [RuleReassignment.mark, RuleReassignment.sheetMark].compactMap { line.range(of: $0) }.map(\.lowerBound).min()
            .map { line[$0...] }
    }

    private static func lowest(of line: String) -> Int? { zooms(of: line)?.low }

    private static func zooms(of line: String) -> ZoomBand? { SheetRuleText.band(of: [line]) }

    /// The numbers that meanings of this one have now: an older sheet quotes the number they shared.
    private static func moved(_ type: Substring) -> [Substring] {
        guard let number = RuleText.code(of: String(type)) else { return [] }
        return WidenedNumber.all.filter { $0.was == number }.map { "[" + TypeMeaning.hex($0.now) }
    }

    private static func find(_ condition: String, type: Substring, in lines: [String]) -> (first: Int, last: Int)? {
        let wanted = JavaPattern.withoutStems(condition)
        for at in lines.indices where RuleText.condition(of: lines[at]).map(JavaPattern.withoutStems) == wanted {
            let last = lines[at].contains("[0x") ? at : at + 1
            if last < lines.count, RuleText.typeToken(of: lines[last]) == type { return (at, last) }
        }
        return nil
    }
}
