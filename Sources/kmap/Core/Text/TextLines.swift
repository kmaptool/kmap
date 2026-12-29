import Foundation

/// The lines of a text, by its UTF-8 bytes. `\r\n` is 1 `Character`, so `split(separator:)` and
/// `components(separatedBy:)` differ, and by platform too.
enum TextLines {
    private static let newline = UInt8(ascii: "\n"), carriageReturn = UInt8(ascii: "\r")

    /// Without the ends: CRLF, LF or CR alone. No empty line after the end of the last one.
    static func of(_ text: String) -> [String] {
        var text = text
        return text.withUTF8 { bytes in
            var lines: [String] = []
            lines.reserveCapacity(bytes.count / 32 + 1)
            var start = 0, at = 0
            func line() -> String { String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<at]), as: UTF8.self) }
            while at < bytes.count {
                let byte = bytes[at]
                guard byte == newline || byte == carriageReturn else {
                    at += 1
                    continue
                }
                lines.append(line())
                at += byte == carriageReturn && at + 1 < bytes.count && bytes[at + 1] == newline ? 2 : 1
                start = at
            }
            if start < at { lines.append(line()) }
            return lines
        }
    }

    /// With an empty line after the end of the last one, for a text to be joined again.
    static func keepingTrailingBlank(_ text: String) -> [String] {
        var out = of(text)
        if text.utf8.last == newline || text.utf8.last == carriageReturn {
            out.append("")
        }
        return out
    }
}
