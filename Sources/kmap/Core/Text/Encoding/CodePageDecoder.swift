import Foundation

/// Reads text in a code page.
enum CodePageDecoder {
    /// - Returns: nil where a byte has no character in the page.
    static func decode<Bytes: Collection>(_ bytes: Bytes, codePage: Int) -> String?
    where Bytes.Element == UInt8 {
        if codePage == CodePage.utf8 { return String(bytes: bytes, encoding: .utf8) }
        guard let table = CodePageTables.all[codePage] else { return latin1(bytes) }
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(bytes.count)
        for byte in bytes {
            if byte < 0x80 {
                scalars.append(UnicodeScalar(byte))
            } else {
                let mapped = table[Int(byte) - 0x80]
                guard mapped != CodePageTables.undefined, let scalar = UnicodeScalar(mapped) else { return nil }
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    /// As `decode`, but a byte without a character becomes the scalar of the same value. A text
    /// that is not UTF-8 is read as Latin-1.
    static func decodeLenient<Bytes: Collection>(_ bytes: Bytes, codePage: Int) -> String
    where Bytes.Element == UInt8 {
        if let whole = decode(bytes, codePage: codePage) { return whole }
        guard let table = CodePageTables.all[codePage] else { return latin1(bytes) }
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(bytes.count)
        for byte in bytes {
            let mapped = byte < 0x80 ? UInt16(byte) : table[Int(byte) - 0x80]
            let value = mapped == CodePageTables.undefined ? UInt16(byte) : mapped
            scalars.append(UnicodeScalar(value) ?? UnicodeScalar(byte))
        }
        return String(scalars)
    }

    /// Each byte becomes the scalar of the same value.
    static func latin1<Bytes: Collection>(_ bytes: Bytes) -> String where Bytes.Element == UInt8 {
        String(String.UnicodeScalarView(bytes.map { UnicodeScalar($0) }))
    }
}
