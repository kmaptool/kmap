import Foundation

/// Reads protobuf in place. A damaged message may give wrong values, but nothing is read outside
/// it.
struct ProtoReader {
    private static let maxVarintBytes = 10

    private(set) var index: Int
    /// Whether a length or a number ran past the end, or a field was of a type it cannot have.
    private(set) var isDamaged = false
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
        isDamaged = true
        while index < bytes.count, bytes[index] & Wire.varintContinuation != 0 { index += 1 }
        if index < bytes.count { index += 1 }
        return result
    }

    /// For a field that is a single number.
    @inline(__always)
    mutating func varint(wire: Int) -> UInt64 {
        guard wire == Wire.varint else {
            _ = misplaced(wire: wire)
            return 0
        }
        return varint()
    }

    mutating func zigzag(wire: Int) -> Int64 { Wire.unzigzag(varint(wire: wire)) }

    mutating func lengthDelimited() -> UnsafeRawBufferPointer {
        let declared = varint()
        let start = index
        let available = bytes.count - start
        let isWhole = declared <= UInt64(available)
        if !isWhole { isDamaged = true }
        index = start + (isWhole ? Int(declared) : available)
        return UnsafeRawBufferPointer(rebasing: bytes[start..<index])
    }

    /// For a field that is a message or a text.
    @inline(__always)
    mutating func lengthDelimited(wire: Int) -> UnsafeRawBufferPointer {
        guard wire == Wire.lengthDelimited else { return misplaced(wire: wire) }
        return lengthDelimited()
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
        default:
            isDamaged = true
            index = bytes.count
        }
    }

    /// Not inlined, as no usual tool writes it.
    @inline(never)
    private mutating func single(wire: Int) -> UnsafeRawBufferPointer {
        guard wire == Wire.varint else { return misplaced(wire: wire) }
        let start = index
        skip(wire: wire)
        return UnsafeRawBufferPointer(rebasing: bytes[start..<index])
    }

    @inline(never)
    private mutating func misplaced(wire: Int) -> UnsafeRawBufferPointer {
        isDamaged = true
        skip(wire: wire)
        return UnsafeRawBufferPointer(rebasing: bytes[index..<index])
    }

    private mutating func advance(by count: Int) {
        guard index <= bytes.count - count else {
            isDamaged = true
            index = bytes.count
            return
        }
        index += count
    }
}
