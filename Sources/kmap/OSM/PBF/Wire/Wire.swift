import Foundation

enum Wire {
    static let varint = 0
    static let fixed64 = 1
    static let lengthDelimited = 2
    static let fixed32 = 5

    static let fixed64Size = 8
    static let fixed32Size = 4

    /// The high bit of a byte is set where another follows.
    static let varintPayloadBits: UInt64 = 7
    static let varintPayloadMask: UInt8 = 0x7F
    static let varintContinuation: UInt8 = 0x80

    /// The type is in the low bits of a field key.
    static let typeBits: UInt64 = 3
    static let typeMask: UInt64 = 7

    /// The sign goes to the low bit, so that small numbers are short.
    @inline(__always)
    static func zigzag(_ value: Int64) -> UInt64 {
        UInt64(bitPattern: (value << 1) ^ (value >> (Int64.bitWidth - 1)))
    }

    @inline(__always)
    static func unzigzag(_ raw: UInt64) -> Int64 {
        Int64(bitPattern: raw >> 1) ^ -Int64(bitPattern: raw & 1)
    }
}
