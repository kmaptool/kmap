import CVector
import Foundation

/// The memory for the values is to have room for 1 per byte. A varint near the end is read by
/// `ProtoReader`, with a check per byte.
enum PackedVarints {
    private static let longest = 10
    /// The vector decoder reads 64 bytes at a time.
    private static let leastVectored = 64

    private static let isVectored: Bool = {
        kmap_varints_prepare()
        return kmap_vector_tier() != 0
    }()

    @inline(__always)
    static func zigzag(_ bytes: UnsafeRawBufferPointer, into out: inout ReusedBuffer<Int64>) {
        out.append(atMost: bytes.count) { zigzag(bytes, into: $0) }
    }

    @inline(__always)
    static func zigzagSums(_ bytes: UnsafeRawBufferPointer, into out: inout ReusedBuffer<Int64>) {
        let sum = out.last ?? 0
        out.append(atMost: bytes.count) { zigzagSums(bytes, after: sum, into: $0) }
    }

    @inline(__always)
    static func int32(_ bytes: UnsafeRawBufferPointer, into out: inout ReusedBuffer<Int32>) {
        out.append(atMost: bytes.count) { int32(bytes, into: $0) }
    }

    /// Returns the number of values.
    static func zigzag(_ bytes: UnsafeRawBufferPointer, into out: UnsafeMutablePointer<Int64>) -> Int {
        var used = 0
        var n = front(bytes, &used) { kmap_varints_zigzag64($0, $1, out, &$2) }
        each(bytes, from: used) { raw in
            out[n] = Wire.unzigzag(raw)
            n += 1
        }
        return n
    }

    /// Wraps, as a damaged stream is not to trap.
    static func zigzagSums(
        _ bytes: UnsafeRawBufferPointer,
        after previous: Int64,
        into out: UnsafeMutablePointer<Int64>
    ) -> Int {
        var used = 0
        var sum = previous
        var n = front(bytes, &used) { kmap_varints_zigzag64_sums($0, $1, out, &$2, &sum) }
        each(bytes, from: used) { raw in
            sum &+= Wire.unzigzag(raw)
            out[n] = sum
            n += 1
        }
        return n
    }

    static func int32(_ bytes: UnsafeRawBufferPointer, into out: UnsafeMutablePointer<Int32>) -> Int {
        var used = 0
        var n = front(bytes, &used) { kmap_varints_low32($0, $1, out, &$2) }
        each(bytes, from: used) { raw in
            out[n] = Int32(truncatingIfNeeded: raw)
            n += 1
        }
        return n
    }

    /// The start of a long field by the vector decoder. Returns the number of values, with the
    /// bytes in `used`.
    @inline(__always)
    private static func front(
        _ bytes: UnsafeRawBufferPointer,
        _ used: inout Int,
        _ decode: (UnsafePointer<UInt8>, Int, inout Int) -> Int
    ) -> Int {
        guard bytes.count >= leastVectored, isVectored, let base = bytes.baseAddress else { return 0 }
        return decode(base.assumingMemoryBound(to: UInt8.self), bytes.count, &used)
    }

    @inline(__always)
    private static func each(_ bytes: UnsafeRawBufferPointer, from: Int, _ body: (UInt64) -> Void) {
        guard let base = bytes.baseAddress, from < bytes.count else { return }
        let start = base.assumingMemoryBound(to: UInt8.self)
        var p = start + from
        // No varint runs past a last byte without the continuation bit.
        let ends = start[bytes.count - 1] < 0x80
        if ends || bytes.count - from >= longest {
            let fastEnd = ends ? start + bytes.count : start + (bytes.count - longest + 1)
            var value: UInt64 = 0
            while p < fastEnd, next(&p, &value) { body(value) }
        }
        var reader = ProtoReader(bytes, from: p - start)
        while !reader.isAtEnd { body(reader.varint()) }
    }

    /// False for a varint longer than `longest`. The first 3 bytes are written out, as the lengths
    /// in a run repeat and are predicted.
    @inline(__always)
    private static func next(_ p: inout UnsafePointer<UInt8>, _ value: inout UInt64) -> Bool {
        let b0 = UInt64(p[0])
        if b0 < 0x80 {
            value = b0
            p += 1
            return true
        }
        let b1 = UInt64(p[1])
        if b1 < 0x80 {
            value = (b0 & 0x7F) | b1 << 7
            p += 2
            return true
        }
        let b2 = UInt64(p[2])
        if b2 < 0x80 {
            value = (b0 & 0x7F) | (b1 & 0x7F) << 7 | b2 << 14
            p += 3
            return true
        }
        var result = (b0 & 0x7F) | (b1 & 0x7F) << 7 | (b2 & 0x7F) << 14
        var shift: UInt64 = 21
        for i in 3..<longest {
            let b = UInt64(p[i])
            result |= (b & 0x7F) << shift
            if b < 0x80 {
                value = result
                p += i + 1
                return true
            }
            shift += 7
        }
        return false
    }
}
