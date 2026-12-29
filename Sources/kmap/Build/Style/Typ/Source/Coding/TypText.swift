import Foundation

/// The characters of a text TYP, read as in mkgmap: UTF-8 after a byte-order mark or a coding line
/// for it, or where the bytes are UTF-8, else the page of the CodePage line.
struct TypText {
    private static let largest: Int64 = 64 << 20

    let text: String
    /// Every character is 1 byte, as in a page without a table.
    let byteForByte: Bool

    init(decoding bytes: [UInt8]) {
        self = Self.marked(bytes) ?? Self.declared(bytes) ?? Self.utf8(bytes) ?? Self.byCodePageLine(bytes)
    }

    private init(_ text: String, byteForByte: Bool = false) {
        self.text = text
        self.byteForByte = byteForByte
    }

    /// Nil also for a file too large to be a TYP source.
    static func read(_ url: URL) -> TypText? {
        guard FileTools.size(of: url) <= largest, let data = try? Data(contentsOf: url) else { return nil }
        return TypText(decoding: [UInt8](data))
    }

    private static func marked(_ bytes: [UInt8]) -> TypText? {
        guard bytes.starts(with: [0xEF, 0xBB, 0xBF]) else { return nil }
        return TypText(String(decoding: bytes.dropFirst(3), as: UTF8.self))
    }

    private static func utf8(_ bytes: [UInt8]) -> TypText? { String(bytes: bytes, encoding: .utf8).map { TypText($0) } }

    /// By the first coding line of lines 1 and 2, as in mkgmap. `utf-8;` or `utf-8-unix` counts as
    /// UTF-8: the copy for mkgmap has it corrected.
    private static func declared(_ bytes: [UInt8]) -> TypText? {
        for line in TextLines.of(CodePageDecoder.latin1(firstTwoLines(of: bytes))).prefix(2) {
            guard let raw = TypCharset.name(in: line) else { continue }
            let name = TypCharset.clean(raw)
            if !name.isEmpty { return text(bytes, in: name, spelt: raw) }
        }
        return nil
    }

    private static func firstTwoLines(of bytes: [UInt8]) -> ArraySlice<UInt8> {
        guard let first = bytes.firstIndex(of: 0x0A) else { return bytes[...] }
        guard let second = bytes[(first + 1)...].firstIndex(of: 0x0A) else { return bytes[...] }
        return bytes[...second]
    }

    private static func text(_ bytes: [UInt8], in charset: String, spelt raw: String) -> TypText {
        let past = isPastASCII(bytes)
        // UTF-8 bytes under a name that mkgmap refuses.
        if past, !TypCharset.javaReads(raw), !TypCharset.javaReads(charset), let text = utf8(bytes) { return text }
        if charset == "utf-8" || charset == "utf8" { return TypText(String(decoding: bytes, as: UTF8.self)) }
        if charset == "iso-8859-1" { return TypText(CodePageDecoder.latin1(bytes)) }
        if charset.hasPrefix("cp") || charset.hasPrefix("windows"), let page = Int(charset.filter(\.isNumber)) {
            return page == CodePage.utf8 ? TypText(String(decoding: bytes, as: UTF8.self)) : text(bytes, page: page)
        }
        // As KOI8-R, which mkgmap reads: the bytes stay as they are.
        return TypText(CodePageDecoder.latin1(bytes), byteForByte: past)
    }

    private static func byCodePageLine(_ bytes: [UInt8]) -> TypText {
        let page = TextLines.of(CodePageDecoder.latin1(bytes)).firstResult { line -> Int? in
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "codepage" else {
                return nil
            }
            return TypCharset.page(in: TypSyntax.stripComment(String(parts[1])))
        }
        return text(bytes, page: page ?? CodePage.westernEuropean)
    }

    private static func text(_ bytes: [UInt8], page: Int) -> TypText {
        TypText(
            CodePageDecoder.decodeLenient(bytes, codePage: page),
            byteForByte: isPastASCII(bytes) && !CodePage.supported.contains(page)
        )
    }

    private static func isPastASCII(_ bytes: [UInt8]) -> Bool { bytes.contains { $0 >= 0x80 } }
}
