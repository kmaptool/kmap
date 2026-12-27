import XCTest

@testable import kmap

final class TIFFLZWTests: XCTestCase {
    /// Long enough for codes of 12 bits and a table begun anew.
    func testWhatIsPackedIsUnpacked() {
        var random = SplitMix64(state: 5)
        let noise = (0..<20_000).map { _ in UInt8.random(in: 0..<8, using: &random) }
        for plain in [[], [7], [UInt8](repeating: 3, count: 5000), noise] {
            XCTAssertEqual(TIFFLZW.decode(packed(plain), expecting: plain.count), plain, "\(plain.count)")
        }
    }

    /// The table has no such code yet, and it is not the next one.
    func testACodeThatCannotBeEndsTheData() {
        XCTAssertEqual(TIFFLZW.decode(bits([(256, 9), (65, 9), (300, 9), (66, 9)]), expecting: 10), [65])
    }

    /// The next code is its own text and 1 byte more.
    func testACodeUsedAsItIsMade() {
        XCTAssertEqual(TIFFLZW.decode(bits([(256, 9), (65, 9), (258, 9), (257, 9)]), expecting: 10), [65, 65, 65])
        XCTAssertEqual(TIFFLZW.decode(bits([(256, 9), (258, 9)]), expecting: 10), [], "after nothing")
    }

    private func packed(_ plain: [UInt8]) -> Data {
        var codes: [(Int, Int)] = [(256, 9)], table: [[UInt8]: Int] = [:], next = 258, width = 9, held: [UInt8] = []
        func code(_ bytes: [UInt8]) -> Int { bytes.count == 1 ? Int(bytes[0]) : table[bytes] ?? -1 }
        for byte in plain {
            let longer = held + [byte]
            if longer.count == 1 || table[longer] != nil {
                held = longer
                continue
            }
            codes.append((code(held), width))
            table[longer] = next
            next += 1
            held = [byte]
            // 1 code early.
            if next == (1 << width) { width += 1 }
            if next == 4094 {
                codes.append((256, 12))
                (table, next, width) = ([:], 258, 9)
            }
        }
        if !held.isEmpty { codes.append((code(held), width)) }
        return bits(codes)
    }

    private func bits(_ codes: [(code: Int, width: Int)]) -> Data {
        var bytes: [UInt8] = [], count = 0
        for (code, width) in codes {
            for bit in (0..<width).reversed() {
                if count % 8 == 0 { bytes.append(0) }
                bytes[count / 8] |= UInt8((code >> bit) & 1) << UInt8(7 - count % 8)
                count += 1
            }
        }
        return Data(bytes)
    }
}
