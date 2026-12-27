import Foundation

@testable import kmap

enum GzipFixture {
    /// A gzip file, with the fields that `flags` names in `fields`. Its CRC is 0.
    static func file(_ contents: [UInt8], flags: UInt8 = 0, fields: [UInt8] = []) -> Data {
        // The body is between a header of 2 bytes and a checksum of 4.
        let body = Deflate.deflate(contents)?.dropFirst(2).dropLast(4) ?? []
        let length = (0..<4).map { UInt8(truncatingIfNeeded: contents.count >> ($0 * 8)) }
        return Data([0x1F, 0x8B, 8, flags, 0, 0, 0, 0, 0, 3] + fields + body + [0, 0, 0, 0] + length)
    }
}
