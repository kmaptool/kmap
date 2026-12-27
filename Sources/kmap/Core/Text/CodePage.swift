import Foundation

/// The single-byte Windows code pages of Garmin labels. The tables are here, as Foundation outside
/// Darwin has only UTF-8, UTF-16, ASCII and Latin-1. Generated from the mappings of unicode.org.
enum CodePage {
    /// UTF-8, which a TYP may declare instead of a single-byte page.
    static let utf8 = 65001

    /// By their numbers in the format.
    static let westernEuropean = 1252
    static let cyrillic = 1251
    static let centralEuropean = 1250
    static let arabic = 1256

    /// The pages mkgmap takes: the `cp<N>` of Java for the Windows and DOS pages that a Garmin
    /// draws, and UTF-8. Another number stops mkgmap at the compile.
    static let mkgmapTakes = Set(
        [utf8, 437, 737, 775, 850, 852, 855, 857, 858, 860, 861, 862, 863, 864, 865, 866, 869, 874, 932, 936, 949, 950]
            + Array(1250...1258)
    )

    /// Degrees east from which map names are likely Cyrillic. Only for a warning.
    static let cyrillicMeridian = 19.0

    /// The pages with a table here. Anything else falls back to Latin-1, as mkgmap does.
    static var supported: [Int] { Array(highHalves.keys).sorted() }

    /// Whether a text can be written in the page letter by letter.
    static func hasTable(_ page: Int) -> Bool {
        page == utf8 || highHalves[page] != nil
    }

    /// The page of a word: "cp1251", "1251" or "utf8". Nil for one without a table.
    static func named(_ name: String) -> Int? {
        let word = name.trimmingCharacters(in: .whitespaces).lowercased()
        if word == "utf8" || word == "utf-8" { return utf8 }
        return Int(word.hasPrefix("cp") ? String(word.dropFirst(2)) : word).flatMap { hasTable($0) ? $0 : nil }
    }

    // MARK: Decoding

    /// - Returns: nil where a byte has no character in the page.
    static func decode<Bytes: Collection>(_ bytes: Bytes, codePage: Int) -> String?
    where Bytes.Element == UInt8 {
        if codePage == utf8 { return String(bytes: bytes, encoding: .utf8) }
        guard let table = highHalves[codePage] else { return latin1(bytes) }
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(bytes.count)
        for byte in bytes {
            if byte < 0x80 {
                scalars.append(UnicodeScalar(byte))
            } else {
                let mapped = table[Int(byte) - 0x80]
                guard mapped != undefined, let scalar = UnicodeScalar(mapped) else { return nil }
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    /// Each byte is the scalar of the same value.
    static func latin1<Bytes: Collection>(_ bytes: Bytes) -> String where Bytes.Element == UInt8 {
        String(String.UnicodeScalarView(bytes.map { UnicodeScalar($0) }))
    }

    /// Decodes in `codePage`, falling back to Latin-1 where the bytes do not fit it.
    /// A byte the page leaves undefined is read as the scalar of the same value, that byte
    /// alone: the rest of the text keeps its page.
    static func decodeLenient<Bytes: Collection>(_ bytes: Bytes, codePage: Int) -> String
    where Bytes.Element == UInt8 {
        if let whole = decode(bytes, codePage: codePage) { return whole }
        guard let table = highHalves[codePage] else { return latin1(bytes) }
        var scalars = String.UnicodeScalarView()
        scalars.reserveCapacity(bytes.count)
        for byte in bytes {
            let mapped = byte < 0x80 ? UInt16(byte) : table[Int(byte) - 0x80]
            scalars.append(UnicodeScalar(mapped == undefined ? UInt16(byte) : mapped) ?? UnicodeScalar(byte))
        }
        return String(scalars)
    }

    // MARK: Encoding

    /// - Parameter lossy: writes `?` for a character not in the page.
    /// - Returns: nil where a character is not in the page, unless `lossy`.
    static func encode(_ text: String, codePage: Int, lossy: Bool = false) -> [UInt8]? {
        // ASCII is the lower half of each page.
        if codePage == utf8 || text.utf8.allSatisfy({ $0 < 0x80 }) { return Array(text.utf8) }
        guard let table = reverse(codePage) else {
            // Latin-1 is the identity on the first 256 scalars.
            var out = [UInt8]()
            out.reserveCapacity(text.unicodeScalars.count)
            for scalar in text.unicodeScalars {
                if scalar.value < 0x100 {
                    out.append(UInt8(scalar.value))
                } else if lossy {
                    out.append(question)
                } else {
                    return nil
                }
            }
            return out
        }
        // These pages have precomposed characters only, so the text is composed first. Nothing
        // below U+0300, the first combining mark, changes.
        var out = [UInt8]()
        let isComposed = text.unicodeScalars.allSatisfy { $0.value < 0x300 }
        let composed = isComposed ? text : text.precomposedStringWithCanonicalMapping
        out.reserveCapacity(composed.unicodeScalars.count)
        for scalar in composed.unicodeScalars {
            if scalar.value < 0x80 {
                out.append(UInt8(scalar.value))
            } else if let byte = table[scalar.value] {
                out.append(byte)
            } else if lossy {
                out.append(question)
            } else {
                return nil
            }
        }
        return out
    }

    // MARK: The tables

    /// No character at this byte. 0xFFFF is a permanent Unicode noncharacter.
    private static let undefined: UInt16 = 0xFFFF

    private static let question: UInt8 = 0x3F

    private static let reverseCache = Locked<[Int: [UInt32: UInt8]]>([:])

    /// Scalar-to-byte table for `codePage`, built once and cached.
    private static func reverse(_ codePage: Int) -> [UInt32: UInt8]? {
        guard let table = highHalves[codePage] else { return nil }
        return reverseCache.withLock { cache in
            if let hit = cache[codePage] { return hit }
            var map = [UInt32: UInt8](minimumCapacity: 128)
            for (offset, scalar) in table.enumerated() where scalar != undefined {
                map[UInt32(scalar)] = UInt8(0x80 + offset)
            }
            cache[codePage] = map
            return map
        }
    }

    /// Bytes 0x80-0xFF for each page; 0x00-0x7F is ASCII in all of them.
    private static let highHalves: [Int: [UInt16]] = [
        // Windows-1250, central European.
        1250: [
            0x20AC, undefined, 0x201A, undefined, 0x201E, 0x2026, 0x2020, 0x2021,
            undefined, 0x2030, 0x0160, 0x2039, 0x015A, 0x0164, 0x017D, 0x0179,
            undefined, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            undefined, 0x2122, 0x0161, 0x203A, 0x015B, 0x0165, 0x017E, 0x017A,
            0x00A0, 0x02C7, 0x02D8, 0x0141, 0x00A4, 0x0104, 0x00A6, 0x00A7,
            0x00A8, 0x00A9, 0x015E, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x017B,
            0x00B0, 0x00B1, 0x02DB, 0x0142, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
            0x00B8, 0x0105, 0x015F, 0x00BB, 0x013D, 0x02DD, 0x013E, 0x017C,
            0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7,
            0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
            0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7,
            0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
            0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7,
            0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
            0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7,
            0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9
        ],
        // Windows-1251, Cyrillic.
        1251: [
            0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021,
            0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
            0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            undefined, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
            0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
            0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
            0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
            0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
            0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417,
            0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
            0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427,
            0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
            0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437,
            0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
            0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447,
            0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F
        ],
        // Windows-1252, western European.
        1252: [
            0x20AC, undefined, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
            0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, undefined, 0x017D, undefined,
            undefined, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, undefined, 0x017E, 0x0178,
            0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
            0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
            0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
            0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
            0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
            0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
            0x00D0, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
            0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x00DD, 0x00DE, 0x00DF,
            0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
            0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
            0x00F0, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
            0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x00FD, 0x00FE, 0x00FF
        ],
        // Windows-1253, Greek.
        1253: [
            0x20AC, undefined, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
            undefined, 0x2030, undefined, 0x2039, undefined, undefined, undefined, undefined,
            undefined, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            undefined, 0x2122, undefined, 0x203A, undefined, undefined, undefined, undefined,
            0x00A0, 0x0385, 0x0386, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
            0x00A8, 0x00A9, undefined, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x2015,
            0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x0384, 0x00B5, 0x00B6, 0x00B7,
            0x0388, 0x0389, 0x038A, 0x00BB, 0x038C, 0x00BD, 0x038E, 0x038F,
            0x0390, 0x0391, 0x0392, 0x0393, 0x0394, 0x0395, 0x0396, 0x0397,
            0x0398, 0x0399, 0x039A, 0x039B, 0x039C, 0x039D, 0x039E, 0x039F,
            0x03A0, 0x03A1, undefined, 0x03A3, 0x03A4, 0x03A5, 0x03A6, 0x03A7,
            0x03A8, 0x03A9, 0x03AA, 0x03AB, 0x03AC, 0x03AD, 0x03AE, 0x03AF,
            0x03B0, 0x03B1, 0x03B2, 0x03B3, 0x03B4, 0x03B5, 0x03B6, 0x03B7,
            0x03B8, 0x03B9, 0x03BA, 0x03BB, 0x03BC, 0x03BD, 0x03BE, 0x03BF,
            0x03C0, 0x03C1, 0x03C2, 0x03C3, 0x03C4, 0x03C5, 0x03C6, 0x03C7,
            0x03C8, 0x03C9, 0x03CA, 0x03CB, 0x03CC, 0x03CD, 0x03CE, undefined
        ],
        // Windows-1254, Turkish.
        1254: [
            0x20AC, undefined, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
            0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, undefined, undefined, undefined,
            undefined, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
            0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, undefined, undefined, 0x0178,
            0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
            0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
            0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
            0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
            0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
            0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
            0x011E, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
            0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0130, 0x015E, 0x00DF,
            0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
            0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
            0x011F, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
            0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0131, 0x015F, 0x00FF
        ]
    ]
}
