import Foundation

/// The identity of a TYP, compiled or source.
///
/// The device ignores a TYP whose family and product differ from those of the map.
struct TypInfo {
    /// After the length of the header, 2 bytes.
    static let signature = Array("GARMIN TYP".utf8)
    private static let codePageOffset = 0x15
    private static let familyIDOffset = 0x2F
    private static let productIDOffset = 0x31
    /// Of a source: the identity may be outside its section.
    private static let headLines = 200

    let url: URL
    let familyID: Int
    let productID: Int
    let isBinary: Bool
    /// Of the labels, nil where the file has none.
    var codePage: Int?

    static func read(_ url: URL) -> TypInfo? {
        url.pathExtension.lowercased() == "txt" ? readText(url) : readBinary(url)
    }

    private static func readBinary(_ url: URL) -> TypInfo? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: 0x40), head.count >= productIDOffset + 2 else {
            return nil
        }
        let bytes = [UInt8](head)
        guard bytes.count > 2 + signature.count,
            Array(bytes[2..<(2 + signature.count)]) == signature
        else { return nil }

        let family = Int(bytes[familyIDOffset]) | (Int(bytes[familyIDOffset + 1]) << 8)
        let product = Int(bytes[productIDOffset]) | (Int(bytes[productIDOffset + 1]) << 8)
        guard family > 0 else { return nil }
        let page = Int(bytes[codePageOffset]) | (Int(bytes[codePageOffset + 1]) << 8)
        return TypInfo(
            url: url,
            familyID: family,
            productID: max(1, product),
            isBinary: true,
            codePage: page > 0 ? page : nil
        )
    }

    private static func readText(_ url: URL) -> TypInfo? {
        guard let text = TypText.read(url)?.text else { return nil }
        var family: Int? = nil
        var product = 1
        var page: Int?
        // Its section may be after a long comment.
        var isInSection = false
        let lines = TextLines.of(text)
        var next = 0
        while next < lines.count {
            let number = next, line = lines[number]
            next += 1
            if let header = TypSyntax.header(of: line) {
                isInSection = header == "[_id]"
                if header == "[_comments]" {
                    next = TypSyntax.blockEnd(of: lines, from: number).next
                    continue
                }
            }
            guard isInSection || number < headLines else {
                if family != nil { break }
                continue
            }
            guard let (key, noted) = TypSyntax.entry(of: line) else { continue }
            let value = noted.split(separator: ";").first.map(String.init) ?? ""
            switch key.uppercased() {
            case "FID": family = TypNumber.decoded(value)
            case "PRODUCTCODE": product = TypNumber.decoded(value) ?? 1
            case "CODEPAGE": page = TypNumber.decoded(value)
            default: break
            }
        }
        guard let family else { return nil }
        return TypInfo(url: url, familyID: family, productID: product, isBinary: false, codePage: page)
    }
}
