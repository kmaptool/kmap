import XCTest

@testable import kmap

/// The same values as by `ProtoReader`, at every tier of vector code on the machine.
final class PackedVarintsTests: XCTestCase {
    private func reference(_ bytes: [UInt8]) -> [UInt64] {
        bytes.withUnsafeBytes { raw in
            var out: [UInt64] = []
            var reader = ProtoReader(raw)
            while !reader.isAtEnd { out.append(reader.varint()) }
            return out
        }
    }

    private func zigzag(_ raw: UInt64) -> Int64 { Int64(bitPattern: raw >> 1) ^ -Int64(bitPattern: raw & 1) }

    private func check(_ bytes: [UInt8], _ note: String) {
        VectorTiers.each { tier in check(bytes, "\(note), tier \(tier)", expecting: reference(bytes)) }
    }

    private func check(_ bytes: [UInt8], _ note: String, expecting expected: [UInt64]) {
        bytes.withUnsafeBytes { raw in
            var plain = [Int64](repeating: 0, count: bytes.count + 1)
            let n = plain.withUnsafeMutableBufferPointer { PackedVarints.zigzag(raw, into: $0.baseAddress!) }
            XCTAssertEqual(Array(plain[0..<n]), expected.map(zigzag), note)

            var sums = [Int64](repeating: 0, count: bytes.count + 1)
            let m = sums.withUnsafeMutableBufferPointer {
                PackedVarints.zigzagSums(raw, after: 0, into: $0.baseAddress!)
            }
            var running: Int64 = 0
            XCTAssertEqual(
                Array(sums[0..<m]),
                expected.map {
                    running &+= zigzag($0); return running
                },
                note
            )

            var narrow = [Int32](repeating: 0, count: bytes.count + 1)
            let k = narrow.withUnsafeMutableBufferPointer { PackedVarints.int32(raw, into: $0.baseAddress!) }
            XCTAssertEqual(Array(narrow[0..<k]), expected.map { Int32(truncatingIfNeeded: $0) }, note)
        }
    }

    private func encoded(_ value: UInt64) -> [UInt8] {
        var out: [UInt8] = []
        var v = value
        while v >= 0x80 {
            out.append(UInt8(v & 0x7F) | 0x80)
            v >>= 7
        }
        out.append(UInt8(v))
        return out
    }

    func testEveryTierBelowTheMachinesOwnIsReached() {
        var tiers: [Int32] = []
        VectorTiers.each { tiers.append($0) }
        XCTAssertEqual(tiers, tiers.sorted(by: >), "from the machine's own tier down")
        XCTAssertEqual(tiers.last, 0, "the lowest is no vector code at all")
        XCTAssertEqual(tiers.count, Int(tiers[0]) + 1, "no tier skipped on the way down")
        // With KMAP_NO_VECTOR there is only the lowest tier.
        guard tiers != [0] else { return }
        #if arch(arm64)
        XCTAssertEqual(tiers, [1, 0], "NEON, then none")
        #elseif arch(x86_64)
        XCTAssertTrue(tiers.contains(1), "SSE2 is part of every x86-64")
        #endif
    }

    func testEveryLengthOfVarintComesOutAsTheReaderReadsIt() {
        var stream: [UInt8] = []
        for bits in 0..<64 {
            stream += encoded(1 << UInt64(bits))
            stream += encoded((1 << UInt64(bits)) - 1)
        }
        stream += encoded(UInt64.max)
        check(stream, "one of each length")
        check([], "nothing at all")
        check([0x00], "a single zero")
    }

    func testWellFormedStreamsOfEverySizeAgree() {
        var random = SplitMix64(state: 20_261_003)
        for size in [1, 2, 9, 10, 11, 19, 20, 21, 100, 5000] {
            var stream: [UInt8] = []
            for _ in 0..<size {
                // As the steps of node ids: short, with a long one now and then.
                let bits =
                    Int.random(in: 0..<20, using: &random) == 0
                    ? Int.random(in: 1...64, using: &random) : Int.random(in: 1...21, using: &random)
                stream += encoded(UInt64.random(in: 0...UInt64.max, using: &random) >> UInt64(64 - bits))
            }
            check(stream, "\(size) values")
        }
    }

    /// The vector decoder takes 16 values of 1 byte, up to 4 of 4 bytes, up to 2 of 8 or 1 alone.
    /// Every mix of them, at every place in 64 bytes.
    func testLongFieldsOfEveryMixOfLengthsAgree() {
        var random = SplitMix64(state: 20_261_005)
        func value(bytes: Int) -> [UInt8] {
            let bits = bytes * 7
            let top: UInt64 = bits >= 64 ? .max : (1 << UInt64(bits)) - 1
            let low: UInt64 = bytes == 1 ? 0 : 1 << UInt64(bits - 7)
            return encoded(UInt64.random(in: low...top, using: &random))
        }
        let mixes: [[Int]] = [
            [1], [2], [3], [4], [5], [8], [9], [10],
            [1, 2], [2, 3], [1, 4], [3, 4], [4, 5], [1, 5], [5, 8], [1, 8], [8, 9], [1, 10],
            [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2],
            [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
        ]
        for mix in mixes {
            for lead in 0..<17 {
                var stream = [UInt8](repeating: 0x01, count: lead)
                while stream.count < 400 { stream += value(bytes: mix.randomElement(using: &random) ?? 1) }
                check(stream, "lengths \(mix) after \(lead) single bytes")
            }
        }
        // 8 to 13 continuation bytes, at each place in 64 bytes.
        for lead in 0..<70 {
            for run in 8...13 {
                var stream: [UInt8] = []
                for _ in 0..<lead { stream += value(bytes: Int.random(in: 1...3, using: &random)) }
                stream += [UInt8](repeating: 0xFF, count: run) + [0x7F]
                for _ in 0..<100 { stream += value(bytes: Int.random(in: 1...3, using: &random)) }
                check(stream, "\(run) continuation bytes after \(lead) values")
            }
        }
    }

    func testMalformedStreamsAgreeWithTheReaderByteForByte() {
        check([0x80], "a continuation byte and no more")
        check([0x81, 0x82, 0x83], "truncated")
        check([UInt8](repeating: 0xFF, count: 9), "9 continuation bytes")
        check([UInt8](repeating: 0xFF, count: 10), "10 continuation bytes")
        check([UInt8](repeating: 0xFF, count: 11) + [0x01, 0x05], "over-long, then a value")
        check([UInt8](repeating: 0x80, count: 40) + [0x00, 0x07, 0x08], "40 continuation bytes, then values")
        check([0x05] + [UInt8](repeating: 0xFF, count: 30), "a value, then a run with no end")
        var random = SplitMix64(state: 20_261_004)
        for _ in 0..<4000 {
            // The vector decoder starts at 64 bytes.
            let count = Int.random(in: 0...200, using: &random)
            // 1 byte in 2 continues, so there are runs of every length.
            let noise = (0..<count).map { _ in UInt8.random(in: 0...255, using: &random) }
            check(noise, "noise \(noise)")
        }
    }

    /// The byte after the field would end the long varint with another value.
    func testNothingPastTheFieldIsRead() {
        let bytes: [UInt8] = [2] + [UInt8](repeating: 0x80, count: 9) + [1]
        var out = [Int64](repeating: -1, count: 16)
        let count = bytes.withUnsafeBytes { raw in
            out.withUnsafeMutableBufferPointer {
                PackedVarints.zigzag(UnsafeRawBufferPointer(rebasing: raw[..<10]), into: $0.baseAddress!)
            }
        }
        XCTAssertEqual(Array(out[..<count]), [1, 0])
    }
}
