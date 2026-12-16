import Foundation

/// Protobuf fields. A 0 is written too, as the fields of the format are required.
///
/// The memory is its own: an array is checked for sharing at every byte.
struct ProtoWriter: ~Copyable {
    static let longestVarint = 10

    private(set) var count = 0
    private var capacity: Int
    private var start: UnsafeMutablePointer<UInt8>

    init(capacity: Int = 64) {
        self.capacity = max(capacity, Self.longestVarint)
        start = .allocate(capacity: self.capacity)
    }

    deinit { start.deallocate() }

    var isEmpty: Bool { count == 0 }

    var bytes: [UInt8] { Array(UnsafeBufferPointer(start: start, count: count)) }

    static func size(of value: UInt64) -> Int {
        (max(1, UInt64.bitWidth - value.leadingZeroBitCount) + 6) / Int(Wire.varintPayloadBits)
    }

    /// With the key, for the fields up to 15.
    static func size(ofField length: Int) -> Int { 1 + size(of: UInt64(length)) + length }

    func withUnsafeBytes<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) rethrows -> Result {
        try body(UnsafeRawBufferPointer(start: start, count: count))
    }

    mutating func reset() { count = 0 }

    mutating func reserve(_ more: Int) {
        if capacity - count < more { grow(by: more) }
    }

    @inline(__always)
    mutating func varint(_ value: UInt64) {
        reserve(Self.longestVarint)
        varintInRoom(value)
    }

    @inline(__always)
    mutating func zigzag(_ value: Int64) {
        varint(Wire.zigzag(value))
    }

    /// Where `longestVarint` bytes are reserved.
    @inline(__always)
    mutating func zigzagInRoom(_ value: Int64) {
        varintInRoom(Wire.zigzag(value))
    }

    /// Each as the step from the one before.
    mutating func zigzagSteps(_ values: UnsafeBufferPointer<Int64>) {
        reserve(values.count * Self.longestVarint)
        var last: Int64 = 0
        for value in values {
            zigzagInRoom(value &- last)
            last = value
        }
    }

    mutating func key(_ field: Int, _ wire: Int) {
        varint(UInt64(field) << Wire.typeBits | UInt64(wire))
    }

    mutating func varintField(_ field: Int, _ value: Int64) {
        key(field, Wire.varint)
        varint(UInt64(bitPattern: value))
    }

    mutating func zigzagField(_ field: Int, _ value: Int64) {
        key(field, Wire.varint)
        zigzag(value)
    }

    mutating func append(_ bytes: UnsafeRawBufferPointer) {
        guard let from = bytes.baseAddress, !bytes.isEmpty else { return }
        reserve(bytes.count)
        UnsafeMutableRawPointer(start + count).copyMemory(from: from, byteCount: bytes.count)
        count += bytes.count
    }

    mutating func bytesField(_ field: Int, _ value: UnsafeRawBufferPointer) {
        key(field, Wire.lengthDelimited)
        varint(UInt64(value.count))
        append(value)
    }

    mutating func bytesField(_ field: Int, _ value: [UInt8]) {
        value.withUnsafeBytes { bytesField(field, $0) }
    }

    mutating func bytesField(_ field: Int, _ value: borrowing ProtoWriter) {
        bytesField(field, UnsafeRawBufferPointer(start: value.start, count: value.count))
    }

    mutating func stringField(_ field: Int, _ value: String) {
        var value = value
        value.withUTF8 { bytesField(field, UnsafeRawBufferPointer($0)) }
    }

    mutating func message(_ field: Int, _ body: (inout ProtoWriter) -> Void) {
        var inner = ProtoWriter()
        body(&inner)
        bytesField(field, inner)
    }

    /// Where `longestVarint` bytes are reserved.
    @inline(__always)
    private mutating func varintInRoom(_ value: UInt64) {
        var value = value
        while value > UInt64(Wire.varintPayloadMask) {
            start[count] = UInt8(truncatingIfNeeded: value) | Wire.varintContinuation
            count &+= 1
            value >>= Wire.varintPayloadBits
        }
        start[count] = UInt8(truncatingIfNeeded: value)
        count &+= 1
    }

    @inline(never)
    private mutating func grow(by more: Int) {
        capacity = max(capacity * 2, count + more)
        let larger = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        larger.update(from: start, count: count)
        start.deallocate()
        start = larger
    }
}
