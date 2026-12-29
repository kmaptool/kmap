import Foundation

/// The bytes a TYP source is written as.
enum TypEncoder {
    /// Declares UTF-8 for mkgmap.
    static let codingLine = "; -*- coding: UTF-8 -*-"

    /// Whether labels in this page stay in their bytes, as there is no table for it. 0 is the
    /// default of mkgmap: such labels are ASCII.
    static func keepsBytes(codePage: Int?) -> Bool {
        guard let codePage, codePage != 0 else { return false }
        return codePage != CodePage.utf8 && !CodePage.supported.contains(codePage)
    }

    /// Of a source made from a compiled TYP in `codePage`.
    static func bytes(of text: String, codePage: Int?) -> Data {
        bytes(of: text, declaring: true, byteForByte: keepsBytes(codePage: codePage))
    }

    /// UTF-8, with a coding line where the text is not ASCII, or always with `declaring`. A text
    /// kept byte for byte is written so, with `?` for what is no byte.
    static func bytes(of text: String, declaring: Bool = false, byteForByte: Bool = false) -> Data {
        if byteForByte {
            return Data(text.unicodeScalars.map { $0.value <= 0xFF ? UInt8($0.value) : UInt8(ascii: "?") })
        }
        return Data((declaring ? declaringUTF8(text) : declaringUTF8IfNeeded(text)).utf8)
    }

    /// ASCII is the same in every page and stays as it is.
    static func declaringUTF8IfNeeded(_ text: String) -> String {
        text.unicodeScalars.contains { !$0.isASCII } ? declaringUTF8(text) : text
    }

    /// The coding line goes first, or mkgmap reads the text by its CodePage line. One for another
    /// charset is removed.
    static func declaringUTF8(_ text: String) -> String {
        func isCoding(_ line: String) -> Bool {
            let lower = line.lowercased()
            return lower.contains("-*-") && lower.contains("coding")
        }
        var lines = TextLines.keepingTrailingBlank(text)
        let head = lines.prefix(2)
        // mkgmap takes the first one.
        if let first = head.firstResult(TypCharset.name), ["utf-8", "utf8"].contains(first) { return text }
        if let at = head.firstIndex(where: isCoding) { lines.remove(at: at) }
        return ([codingLine] + lines).joined(separator: text.contains("\r\n") ? "\r\n" : "\n")
    }
}
