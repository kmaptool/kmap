import Foundation

/// Reads protobuf in place. A damaged message gives wrong values, but nothing is read outside it.
struct ProtoReader {
    private static let maxVarintBytes = 10

    private(set) var index: Int
    private let bytes: UnsafeRawBufferPointer

    init(_ bytes: UnsafeRawBufferPointer, from: Int = 0) {
        self.bytes = bytes
        self.index = from
    }

    var isAtEnd: Bool { index >= bytes.count }

    mutating func nextField() -> (number: Int, wire: Int)? {
        guard index < bytes.count else { return nil }
        let key = varint()
        return (number: Int(key >> Wire.typeBits), wire: Int(key & Wire.typeMask))
    }

    mutating func varint() -> UInt64 {
        if index < bytes.count, bytes[index] < Wire.varintContinuation {
            index += 1
            return UInt64(bytes[index - 1])
        }
        var result: UInt64 = 0
        var shift: UInt64 = 0
        var read = 0
        while index < bytes.count, read < Self.maxVarintBytes {
            let byte = bytes[index]
            index += 1
            read += 1
            result |= UInt64(byte & Wire.varintPayloadMask) << shift
            if byte & Wire.varintContinuation == 0 { return result }
            shift += Wire.varintPayloadBits
        }
        // Cut short or too long.
        while index < bytes.count, bytes[index] & Wire.varintContinuation != 0 { index += 1 }
        if index < bytes.count { index += 1 }
        return result
    }

    mutating func zigzag() -> Int64 { Wire.unzigzag(varint()) }

    mutating func lengthDelimited() -> UnsafeRawBufferPointer {
        let declared = varint()
        let start = index
        let available = bytes.count - start
        let count = declared > UInt64(available) ? available : Int(declared)
        index = start + count
        return UnsafeRawBufferPointer(rebasing: bytes[start..<index])
    }

    /// The bytes of a repeated number: the format allows a field per value too.
    @inline(__always)
    mutating func packed(wire: Int) -> UnsafeRawBufferPointer {
        wire == Wire.lengthDelimited ? lengthDelimited() : single(wire: wire)
    }

    /// An unknown type ends the message.
    mutating func skip(wire: Int) {
        switch wire {
        case Wire.varint: _ = varint()
        case Wire.fixed64: advance(by: Wire.fixed64Size)
        case Wire.lengthDelimited: _ = lengthDelimited()
        case Wire.fixed32: advance(by: Wire.fixed32Size)
        default: index = bytes.count
        }
    }

    /// Not inlined, as no usual tool writes it.
    @inline(never)
    private mutating func single(wire: Int) -> UnsafeRawBufferPointer {
        let start = index
        skip(wire: wire)
        return UnsafeRawBufferPointer(rebasing: bytes[start..<(wire == Wire.varint ? index : start)])
    }

    private mutating func advance(by count: Int) {
        index = index > bytes.count - count ? bytes.count : index + count
    }
}
