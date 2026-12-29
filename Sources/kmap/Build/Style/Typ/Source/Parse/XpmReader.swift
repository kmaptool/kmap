import Foundation

/// The pictures of a TYP source: header, palette, rows.
enum XpmReader {
    /// - Returns: the block, and the index of the first line after it.
    static func read(header: String, following body: [String], from start: Int) -> (XpmBlock?, Int) {
        // A note after the 2nd quote may have quotes too.
        let trimmed = header.trimmingCharacters(in: .whitespaces)
        let numbers = (trimmed.hasPrefix("\"") ? TypSyntax.firstQuoted(trimmed) : trimmed)
            .split { $0 == " " || $0 == "\t" }
            // Some files have a letter for the height, as "32 h 4 1".
            .map { Int($0) ?? 0 }
        guard numbers.count >= 4 else { return (nil, start) }
        let (width, declared) = (numbers[0], numbers[2])
        // The format has 1 or 2. A larger number would overflow later.
        let perPixel = min(max(numbers[3], 0), 8)

        var palette: [(key: String, colour: String?)] = []
        var rows: [String] = []
        let end = end(of: body, from: start, before: body.count) { line in
            if palette.count < declared, let entry = paletteEntry(line, keyLength: perPixel) {
                palette.append(entry)
            } else {
                rows.append(row(line, width: declared > 0 ? width : 0, keyLength: perPixel))
            }
        }
        let block = XpmBlock(
            width: width,
            height: numbers[1],
            declaredColours: declared,
            charsPerPixel: perPixel,
            palette: palette,
            rows: rows
        )
        return (block, end)
    }

    /// Where the quoted lines of a picture end. Blank lines before a quoted one are inside, as in
    /// mkgmap.
    /// - Parameter each: called with each quoted line, trimmed.
    static func end(
        of lines: [String],
        from first: Int,
        before limit: Int,
        each: (String) -> Void = { _ in }
    ) -> Int {
        var end = first
        var at = first
        while at < limit {
            let line = lines[at].trimmingCharacters(in: .whitespaces)
            guard line.isEmpty || line.hasPrefix("\"") else { break }
            at += 1
            if line.isEmpty { continue }
            end = at
            each(line)
        }
        return end
    }

    /// `"a c #F8FCF8"` or `". c none"`, with an `alpha=` after it. The key goes by its width, as it
    /// may be a space, a semicolon or a quote. The colour is the word after `c`.
    static func paletteEntry(_ line: String, keyLength: Int) -> (key: String, colour: String?)? {
        let width = max(1, keyLength)
        let inside = line.dropFirst()
        guard inside.count >= width + 2 else { return nil }
        let key = String(inside.prefix(width))
        func blank(_ c: Character) -> Bool { c == " " || c == "\t" }
        // `c` as a word, then `none`, or `#` and digits with or without a space between.
        let rest = inside.dropFirst(width).drop(while: blank)
        guard rest.first == "c", let next = rest.dropFirst().first, blank(next) || next == "#" else { return nil }
        let value = rest.dropFirst().drop(while: blank)
        let hash = value.first == "#"
        let digits = hash ? value.dropFirst().drop(while: blank) : value
        let word = digits.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        let after = digits.dropFirst(word.count).drop(while: blank)
        guard after.first == "\"" else { return nil }
        let alpha = XpmAlpha.level(in: String(after.dropFirst()))
        if !hash, word.lowercased() == "none" { return (key, XpmAlpha.laid(alpha, on: nil)) }
        guard hash, !word.isEmpty else { return nil }
        // 6 hex digits, or the first 8 of more. Any other colour stays as written, for display and
        // to survive an edit.
        let hex = word.count == 6 ? word : word.prefix(8)
        guard word.count == 6 || word.count >= 8, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
            return (key, "#" + word.uppercased())
        }
        return (key, XpmAlpha.laid(alpha, on: "#" + hex.uppercased()))
    }

    /// Cut to the width of the picture, as in mkgmap. A true-colour row, `width` 0, is whole.
    private static func row(_ line: String, width: Int, keyLength: Int) -> String {
        let (wide, overflowed) = width.multipliedReportingOverflow(by: max(1, keyLength))
        let inside = line.dropFirst()
        guard !overflowed, wide > 0, inside.count >= wide else { return TypSyntax.unquote(line) }
        return String(inside.prefix(wide))
    }
}
