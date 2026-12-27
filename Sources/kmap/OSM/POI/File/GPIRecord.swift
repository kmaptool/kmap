import Foundation

/// A record of a `.gpi`: a tag, flags, the size of the payload, and the payload, which may end with
/// records of its own.
enum GPIRecord {
    /// Of the tag, the flags and the size.
    static let headerSize = 8
    /// The size of the payload without the records at its end follows the header.
    private static let nested: UInt16 = 8

    static func bytes(_ tag: UInt16, _ payload: Data) -> Data {
        u16(tag) + u16(0) + u32(UInt32(payload.count)) + payload
    }

    static func bytes(_ tag: UInt16, _ own: Data, records: Data) -> Data {
        u16(tag) + u16(nested) + u32(UInt32(own.count + records.count)) + u32(UInt32(own.count)) + own + records
    }

    /// A list of texts by language. There is 1, as a map is built in 1.
    static func text(_ bytes: [UInt8]) -> Data {
        let block = Data("EN".utf8) + u16(UInt16(bytes.count)) + Data(bytes)
        return u32(UInt32(block.count)) + block
    }

    static func u16(_ value: UInt16) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    static func u32(_ value: UInt32) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
    static func i32(_ value: Int32) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
}
