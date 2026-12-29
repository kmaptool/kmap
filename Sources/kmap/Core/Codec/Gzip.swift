import Foundation

/// Reads a gzip file of 1 member. Its CRC is not checked.
enum Gzip {
    private enum Flag {
        static let headerCheck: UInt8 = 2, extra: UInt8 = 4, name: UInt8 = 8, comment: UInt8 = 16
    }

    /// The signature, then deflate.
    private static let magic: [UInt8] = [0x1F, 0x8B, 8]
    private static let headerLength = 10, trailerLength = 8
    /// The most that deflate shrinks: a larger length in the trailer is damage.
    private static let mostRatio = 1032

    private static let damage = DeflateFailure.corrupt(Deflate.badData)

    static func contents(of file: Data) throws -> [UInt8] {
        let bytes = [UInt8](file), end = bytes.count - trailerLength
        guard bytes.starts(with: magic), let start = bodyStart(bytes), start < end else { throw damage }
        let length = bytes.suffix(4).reversed().reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length <= (end - start) * mostRatio else { throw damage }
        return try [UInt8](unsafeUninitializedCapacity: length) { out, filled in
            filled = try bytes.withUnsafeBytes {
                try Deflate.inflateBody(UnsafeRawBufferPointer(rebasing: $0[start..<end]), into: out)
            }
            guard filled == length else { throw DeflateFailure.unexpectedSize(expected: length, got: filled) }
        }
    }

    /// Past the header and the fields that its flags name. Nil where the file ends before.
    private static func bodyStart(_ bytes: [UInt8]) -> Int? {
        guard bytes.count > headerLength else { return nil }
        let flags = bytes[3]
        var at = headerLength
        if flags & Flag.extra != 0 {
            guard at + 2 <= bytes.count else { return nil }
            at += 2 + Int(bytes[at]) + Int(bytes[at + 1]) << 8
        }
        for text in [Flag.name, Flag.comment] where flags & text != 0 {
            guard at < bytes.count, let zero = bytes[at...].firstIndex(of: 0) else { return nil }
            at = zero + 1
        }
        if flags & Flag.headerCheck != 0 { at += 2 }
        return at < bytes.count ? at : nil
    }
}
