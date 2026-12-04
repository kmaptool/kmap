import Foundation

/// Changes the type of a rule found by its condition and type: deleted, moved, or kept with
/// strokes above it.
enum RuleRetyping {
    static func apply(old: [String], new: [String], to text: inout String) -> Bool {
        guard let type = RuleText.typeToken(of: old.joined(separator: "\n")),
            let condition = RuleText.condition(of: old[0]),
            new.allSatisfy({ isOfRule($0, with: condition) })
        else { return false }
        var lines = text.components(separatedBy: "\n")
        guard let (first, last) = find(condition, type: type, in: lines) else { return false }
        if let closing = new.last {
            guard let newType = RuleText.typeToken(of: closing) else { return false }
            let resolution = lines[last].range(of: "resolution [0-9-]+", options: .regularExpression)
                .map { String(lines[last][$0]) }
            let moved = lines[last].replacingOccurrences(of: String(type), with: String(newType))
            lines[last] = pinned(moved, to: ZoomBand(of: closing))
            // The rule ends the object's way, so the strokes go above it.
            lines.insert(contentsOf: new.dropLast(old.count).map { stroke($0, at: resolution) }, at: first)
        } else {
            lines.removeSubrange(first...last)
        }
        text = lines.joined(separator: "\n")
        return true
    }

    /// Without the name, which the rule below sets in the language of the map. At the resolution
    /// of the rule unless it has a band.
    static func stroke(_ line: String, at resolution: String?) -> String {
        // Not by pattern: `${name}` puts a closing brace inside the block.
        var out = line
        if let open = out.firstIndex(of: "{"),
            let type = out.range(of: "[0x"),
            let close = out[open..<type.lowerBound].lastIndex(of: "}")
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

    /// Other strokes draw the zooms outside the band. No coarser than it is drawn now.
    static func pinned(_ line: String, to band: ZoomBand?) -> String {
        guard var band, ZoomBand(of: line) == nil,
            let found = line.range(of: "resolution [0-9]+", options: .regularExpression)
        else { return line }
        band.low = max(band.low, Int(line[found].dropFirst("resolution ".count)) ?? band.low)
        return band.low <= band.high ? line.replacingCharacters(in: found, with: band.text) : line
    }

    private static func isOfRule(_ line: String, with condition: String) -> Bool {
        !line.contains("[0x") || line.trimmingCharacters(in: .whitespaces).hasPrefix("[")
            || RuleText.condition(of: line) == condition
    }

    private static func find(_ condition: String, type: Substring, in lines: [String]) -> (first: Int, last: Int)? {
        for at in lines.indices where RuleText.condition(of: lines[at]) == condition {
            let last = lines[at].contains("[0x") ? at : at + 1
            if last < lines.count, RuleText.typeToken(of: lines[last]) == type { return (at, last) }
        }
        return nil
    }
}
