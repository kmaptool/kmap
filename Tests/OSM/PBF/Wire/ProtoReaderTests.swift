import XCTest

@testable import kmap

final class ProtoReaderTests: XCTestCase {
    /// The bytes are to live as long as the reader.
    private func read<T>(_ bytes: [UInt8], _ body: (inout ProtoReader) -> T) -> T {
        var storage = bytes
        return storage.withUnsafeMutableBytes { raw in
            var reader = ProtoReader(UnsafeRawBufferPointer(raw))
            return body(&reader)
        }
    }

    private func written(_ body: (inout ProtoWriter) -> Void) -> [UInt8] {
        var writer = ProtoWriter()
        body(&writer)
        return writer.bytes
    }

    func testVarintEncodingIsTheCanonicalOne() {
        XCTAssertEqual(written { $0.varint(0) }, [0])
        XCTAssertEqual(written { $0.varint(1) }, [1])
        XCTAssertEqual(written { $0.varint(127) }, [0x7F])
        XCTAssertEqual(written { $0.varint(128) }, [0x80, 0x01])
        XCTAssertEqual(written { $0.varint(300) }, [0xAC, 0x02])
        XCTAssertEqual(written { $0.varint(16383) }, [0xFF, 0x7F])
        XCTAssertEqual(written { $0.varint(16384) }, [0x80, 0x80, 0x01])
        XCTAssertEqual(
            written { $0.varint(UInt64.max) },
            [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]
        )
    }

    func testVarintRoundTripsEveryBoundary() {
        var values: [UInt64] = [
            0, 1, 2, 127, 128, 129, 255, 256, 16383, 16384,
            UInt64(UInt32.max), UInt64(UInt32.max) + 1, UInt64.max
        ]
        // The length changes at every 7th bit.
        for bit in 0..<64 {
            let value = UInt64(1) << bit
            values.append(value)
            values.append(value &- 1)
            values.append(value &+ 1)
        }
        for value in values {
            let bytes = written { $0.varint(value) }
            XCTAssertEqual(read(bytes) { $0.varint() }, value, "varint \(value)")
        }
    }

    func testVarintLengthGrowsEverySevenBits() {
        for length in 1...10 {
            let value = length == 10 ? UInt64.max : (UInt64(1) << (7 * length)) - 1
            XCTAssertEqual(
                written { $0.varint(value) }.count,
                length,
                "\(value) should take \(length) byte(s)"
            )
        }
    }

    func testZigzagRoundTripsAcrossTheWholeSignedRange() {
        var values: [Int64] = [0, -1, 1, -2, 2, 63, -64, Int64.max, Int64.min]
        for bit in 0..<63 {
            let value = Int64(1) << bit
            values.append(value)
            values.append(-value)
            values.append(value &- 1)
        }
        for value in values {
            let bytes = written { $0.zigzag(value) }
            XCTAssertEqual(read(bytes) { Wire.unzigzag($0.varint()) }, value, "zigzag \(value)")
        }
    }

    func testZigzagUsesTheEncodingProtobufSpecifies() {
        XCTAssertEqual(written { $0.zigzag(0) }, [0])
        XCTAssertEqual(written { $0.zigzag(-1) }, [1])
        XCTAssertEqual(written { $0.zigzag(1) }, [2])
        XCTAssertEqual(written { $0.zigzag(-2) }, [3])
        XCTAssertEqual(written { $0.zigzag(2147483647) }, [0xFE, 0xFF, 0xFF, 0xFF, 0x0F])
    }

    func testFieldKeysCarryNumberAndWireType() {
        for number in [1, 2, 15, 16, 100, 1000, 536_870_911] {
            for wire in [0, 1, 2, 5] {
                let bytes = written { $0.key(number, wire) }
                let field = read(bytes) { $0.nextField() }
                XCTAssertEqual(field?.number, number)
                XCTAssertEqual(field?.wire, wire)
            }
        }
    }

    func testNextFieldReturnsNilAtTheEnd() {
        XCTAssertNil(read([]) { $0.nextField() })
        let one = written { $0.varintField(1, 42) }
        let count = read(one) { reader -> Int in
            var seen = 0
            while reader.nextField() != nil {
                _ = reader.varint()
                seen += 1
            }
            return seen
        }
        XCTAssertEqual(count, 1)
    }

    func testLengthDelimitedIsAWindowOnTheSameMemory() {
        let payload: [UInt8] = [10, 20, 30, 40]
        let bytes = written { $0.bytesField(1, payload) }
        let copy = read(bytes) { reader -> [UInt8] in
            _ = reader.nextField()
            return Array(reader.lengthDelimited())
        }
        XCTAssertEqual(copy, payload)
    }

    func testEmptyLengthDelimitedIsEmptyAndNotNil() {
        let bytes = written { $0.bytesField(1, []) }
        let copy = read(bytes) { reader -> [UInt8] in
            _ = reader.nextField()
            return Array(reader.lengthDelimited())
        }
        XCTAssertEqual(copy, [])
    }

    func testStringFieldSurvivesTheAlphabetsAMapNeeds() {
        for text in ["", "Monaco", "Ливадия", "Großglockner", "北京", "🏔 Peak"] {
            let bytes = written { $0.stringField(1, text) }
            let decoded = read(bytes) { reader -> String in
                _ = reader.nextField()
                return String(decoding: reader.lengthDelimited(), as: UTF8.self)
            }
            XCTAssertEqual(decoded, text)
        }
    }

    func testSkipStepsOverEachWireTypeExactly() {
        // The format has no fixed-width fields, so they are made by hand.
        var bytes: [UInt8] = []
        bytes += written { w in
            w.key(1, 0); w.varint(300)
        }  // varint
        bytes += written { $0.key(2, 1) } + [UInt8](repeating: 7, count: 8)  // fixed64
        bytes += written { $0.bytesField(3, [1, 2, 3]) }  // length-delimited
        bytes += written { $0.key(4, 5) } + [UInt8](repeating: 9, count: 4)  // fixed32
        bytes += written { $0.varintField(5, 99) }  // the one to land on
        let value = read(bytes) { reader -> Int64? in
            while let field = reader.nextField() {
                if field.number == 5 { return Int64(bitPattern: reader.varint()) }
                reader.skip(wire: field.wire)
            }
            return nil
        }
        XCTAssertEqual(value, 99)
    }

    func testAnUnknownWireTypeAbandonsTheMessageRatherThanGuessing() {
        // Types 3 and 4 are the withdrawn groups, of no known length.
        let bytes = written { w in
            w.key(1, 3)
            w.varint(12345)
        }
        let finished = read(bytes) { reader -> Bool in
            guard let field = reader.nextField() else { return false }
            reader.skip(wire: field.wire)
            return reader.isAtEnd
        }
        XCTAssertTrue(finished)
    }

    func testATruncatedVarintStopsAtTheEndOfTheBuffer() {
        let bytes = [UInt8](repeating: 0x80, count: 5)
        let value = read(bytes) { $0.varint() }
        XCTAssertEqual(value, 0)
    }

    func testAVarintLongerThanSixtyFourBitsDoesNotRunAway() {
        let bytes = [UInt8](repeating: 0xFF, count: 11) + [0x01]
        let isDamaged = read(bytes) { reader -> Bool in
            _ = reader.varint()
            return reader.isDamaged
        }
        XCTAssertTrue(isDamaged)
    }

    func testALengthPastTheEndOfTheBufferIsClampedNotObeyed() {
        var bytes = written { $0.key(1, 2) }
        bytes.append(contentsOf: written { $0.varint(1000) })
        bytes.append(contentsOf: [1, 2, 3])
        let window = read(bytes) { reader -> Int in
            _ = reader.nextField()
            return reader.lengthDelimited().count
        }
        XCTAssertEqual(window, 3)
    }

    func testAnAbsurdLengthIsRefusedRatherThanCrashing() {
        // 2^63 does not fit an Int.
        var bytes = written { $0.key(1, 2) }
        bytes.append(contentsOf: written { $0.varint(UInt64(1) << 63) })
        bytes.append(contentsOf: [1, 2, 3])
        let window = read(bytes) { reader -> Int in
            _ = reader.nextField()
            return reader.lengthDelimited().count
        }
        XCTAssertEqual(window, 3)
    }

    func testSkippingAnAbsurdLengthLeavesTheReaderAtTheEnd() {
        var bytes = written { $0.key(1, 2) }
        bytes.append(contentsOf: written { $0.varint(UInt64.max) })
        let atEnd = read(bytes) { reader -> Bool in
            guard let field = reader.nextField() else { return false }
            reader.skip(wire: field.wire)
            return reader.isAtEnd
        }
        XCTAssertTrue(atEnd)
    }

    func testSkippingFixedWidthFieldsPastTheEndDoesNotOverrun() {
        for wire in [1, 5] {
            let bytes = written { $0.key(1, wire) }  // key, then nothing
            let atEnd = read(bytes) { reader -> Bool in
                guard let field = reader.nextField() else { return false }
                reader.skip(wire: field.wire)
                return reader.isAtEnd
            }
            XCTAssertTrue(atEnd, "wire \(wire)")
        }
    }

    func testAPackedRunOfZigzagsComesBackInOrder() {
        let deltas: [Int64] = [1, -1, 1_000_000, -1_000_000, 0, Int64.max, Int64.min]
        let payload = written { w in for d in deltas { w.zigzag(d) } }
        let bytes = written { $0.bytesField(2, payload) }
        let decoded = read(bytes) { reader -> [Int64] in
            _ = reader.nextField()
            var packed = ProtoReader(reader.lengthDelimited())
            var out: [Int64] = []
            while !packed.isAtEnd { out.append(Wire.unzigzag(packed.varint())) }
            return out
        }
        XCTAssertEqual(decoded, deltas)
    }

    func testASingleNumberOfAnotherTypeIsDamageAndIsSkipped() {
        let bytes = written {
            $0.bytesField(1, [7, 7])
            $0.varintField(2, 5)
        }
        read(bytes) { reader in
            let first = reader.nextField()
            XCTAssertEqual(reader.varint(wire: first?.wire ?? 0), 0)
            XCTAssertTrue(reader.isDamaged)
            let second = reader.nextField()
            XCTAssertEqual(second?.number, 2)
            XCTAssertEqual(reader.zigzag(wire: second?.wire ?? 0), -3)
        }
    }

    func testARepeatedNumberOfAnotherTypeIsSkipped() {
        let bytes: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
        bytes.withUnsafeBytes { raw in
            for (wire, taken, index) in [
                (Wire.fixed64, 0, 8), (Wire.fixed32, 0, 4), (Wire.varint, 1, 1), (Wire.lengthDelimited, 1, 2)
            ] {
                var reader = ProtoReader(raw)
                XCTAssertEqual(reader.packed(wire: wire).count, taken, "\(wire)")
                XCTAssertEqual(reader.index, index, "\(wire)")
            }
        }
    }
}
