import Foundation

/// The charset probe of mkgmap: a coding line of lines 1 and 2, or else the first `CodePage=` line.
/// mkgmap fails on a name that Java does not have.
enum MkgmapCharsetProbe {
    private static let codePageKey = "CodePage="

    /// Java reads these as `cpN`. A page missing here only costs a copy that declares UTF-8.
    private static let javaPages = Set(
        [437, 737, 775, 850, 852, 855, 857, 858, 862, 866, 874, 65001] + Array(1250...1258)
    )

    /// A note after the number or a page of 0 is enough.
    static func fails(on text: String) -> Bool {
        for (number, line) in TextLines.of(text).enumerated() {
            if number < 2, let name = TypCharset.name(in: line) { return !TypCharset.javaReads(name) }
            guard line.hasPrefix(codePageKey) else { continue }
            guard let page = TypCharset.page(in: String(line.dropFirst(codePageKey.count))) else { return true }
            return !javaPages.contains(page)
        }
        return false
    }

    /// With both lines as the probe takes them, for a copy that declares no UTF-8.
    static func mended(_ text: String) -> String { withCodingLine(withPlainCodePage(text)) }

    /// Without the line where it has no number.
    static func withPlainCodePage(_ text: String) -> String {
        var lines = TextLines.keepingTrailingBlank(text)
        guard let at = lines.firstIndex(where: { $0.hasPrefix(codePageKey) }) else { return text }
        let value = TypSyntax.stripComment(String(lines[at].dropFirst(codePageKey.count)))
        if let page = TypNumber.decoded(value), page > 0 {
            lines[at] = "\(codePageKey)\(page)"
        } else {
            lines.remove(at: at)
        }
        return lines.joined(separator: "\n")
    }

    /// With the name corrected, or without the line where Java has no such charset.
    static func withCodingLine(_ text: String) -> String {
        var lines = TextLines.keepingTrailingBlank(text)
        guard let at = lines.prefix(2).firstIndex(where: { TypCharset.name(in: $0) != nil }),
            let raw = TypCharset.name(in: lines[at]), !TypCharset.javaReads(raw)
        else { return text }
        let clean = TypCharset.clean(raw)
        if TypCharset.javaReads(clean) {
            lines[at] = "; -*- coding: \(clean) -*-"
        } else {
            lines.remove(at: at)
        }
        return lines.joined(separator: "\n")
    }
}
