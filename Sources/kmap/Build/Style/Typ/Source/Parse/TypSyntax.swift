import Foundation

/// The lines of a TYP source as mkgmap reads them: headers, `Key=Value` entries, labels, comments.
enum TypSyntax {
    /// The end of the body and where reading goes on: at `[end]`, the next header or the end of the
    /// file. Trailing blanks and comments belong to the next block. `[_comments]` ends only at
    /// `[end]`.
    static func blockEnd(of lines: [String], from start: Int) -> (end: Int, next: Int) {
        let comments = header(of: lines[start]) == "[_comments]"
        var i = start + 1
        while i < lines.count {
            let line = lines[i].trimmingCharacters(in: .whitespacesAndNewlines)
            // In `[_comments]` an `[end]` after a symbol is text.
            if header(of: line) == "[end]", !comments || line.hasPrefix("[") { return (i, i + 1) }
            if passingSymbols(line).hasPrefix("["), !comments { break }
            i += 1
        }
        var close = i
        while close > start + 1 {
            let line = lines[close - 1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.isEmpty || line.hasPrefix(";") else { break }
            close -= 1
        }
        return (close, close)
    }

    /// Where a line is added to a section: before its `[end]`, or after its last line where there
    /// is none.
    static func closingLine(of section: TypSection, in lines: [String]) -> Int {
        let last = section.lines.upperBound - 1
        return last > section.lines.lowerBound && header(of: lines[last]) == "[end]" ? last : section.lines.upperBound
    }

    /// In lower case. After the `]` only spaces and a `;` comment are allowed. Spaces inside are
    /// skipped: `[ _polygon ]` is `[_polygon]`.
    static func header(of line: String) -> String? {
        // Most lines are none, and the search for a byte is quick.
        guard line.utf8.contains(UInt8(ascii: "[")) else { return nil }
        let trimmed = String(passingSymbols(line)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), let close = trimmed.firstIndex(of: "]") else { return nil }
        let rest = trimmed[trimmed.index(after: close)...].trimmingCharacters(in: .whitespaces)
        guard rest.isEmpty || rest.hasPrefix(";") else { return nil }
        return trimmed[...close].filter { !$0.isWhitespace }.lowercased()
    }

    /// `Key=Value`, or `Key:Value` of TYPViewer: the key without spaces, the value to the end of
    /// the line with any `;`. Nil for any other line.
    static func entry(of line: String) -> (key: String, value: String)? {
        let start = passingSymbols(line)
        let key = start.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        let rest = start.dropFirst(key.count).drop { $0 == " " || $0 == "\t" }
        guard !key.isEmpty, rest.first == "=" || rest.first == ":" else { return nil }
        return (String(key), String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    /// With `String1=` as `String=`: in mkgmap any key with this start is a label.
    static func keyValue(_ line: String) -> (key: String, value: String)? {
        guard let (key, value) = entry(of: line) else { return nil }
        return (key.lowercased().hasPrefix("string") ? "String" : key, value)
    }

    /// In any case, and with spaces around the `=`.
    static func sets(_ key: String, _ line: String) -> Bool {
        entry(of: line)?.key.caseInsensitiveCompare(key) == .orderedSame
    }

    static func typeCode(of line: String) -> Int? {
        guard let (key, value) = entry(of: line), key.caseInsensitiveCompare("Type") == .orderedSame else { return nil }
        return TypNumber.decoded(value.split(separator: ";").first.map(String.init) ?? "")
    }

    /// `String=0x19,text`: a number before the first comma is the language. Without one the value
    /// is a label in language 0.
    static func label(in value: String) -> (language: Int, text: String) {
        if let comma = value.firstIndex(of: ",") {
            let head = String(value[value.startIndex..<comma])
            if head == head.trimmingCharacters(in: .whitespaces), let language = TypNumber.decoded(head) {
                return (language, String(value[value.index(after: comma)...]))
            }
        }
        return (0, value)
    }

    /// Without the start that mkgmap skips: spaces and any symbol but `;`, `[` and a quote.
    /// `#LineWidth=4` sets the width, `#[_line]` opens a section.
    static func passingSymbols(_ line: String) -> Substring {
        line.drop { $0.isWhitespace || !($0.isLetter || $0.isNumber || $0 == "_" || ";[\"".contains($0)) }
    }

    static func indentation(of line: String) -> String {
        String(line.prefix { $0 == " " || $0 == "\t" })
    }

    /// A `;` in quotes is no comment.
    static func stripComment(_ text: String) -> String {
        var inQuotes = false
        return String(
            text.prefix { ch in
                if ch == "\"" { inQuotes.toggle() }
                return ch != ";" || inQuotes
            }
        )
    }

    /// From the first quote to the last.
    static func unquote(_ text: String) -> String {
        guard text.hasPrefix("\""), text.count >= 2 else { return text }
        let body = text.dropFirst()
        guard let close = body.lastIndex(of: "\"") else { return String(body) }
        return String(body[body.startIndex..<close])
    }

    /// Between the first 2 quotes, or all of it where there are none.
    static func firstQuoted(_ text: String) -> String {
        guard let open = text.firstIndex(of: "\"") else { return text }
        return String(text[text.index(after: open)...].prefix { $0 != "\"" })
    }
}
