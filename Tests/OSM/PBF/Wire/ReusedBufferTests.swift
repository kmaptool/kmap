import XCTest

@testable import kmap

final class ReusedBufferTests: XCTestCase {
    func testAReusedBufferAppendsAndKeepsItsStorage() {
        var out = ReusedBuffer<Int32>(zero: 0)
        let bytes: [UInt8] = [0x01, 0x02, 0x03, 0x04, 0x05]
        func fill() {
            bytes.withUnsafeBytes { raw in out.append(atMost: raw.count) { PackedVarints.int32(raw, into: $0) } }
        }
        fill()
        XCTAssertEqual(Array(out.slice), [1, 2, 3, 4, 5])

        fill()
        XCTAssertEqual(Array(out.slice), [1, 2, 3, 4, 5, 1, 2, 3, 4, 5])
        let address = out.storage.withUnsafeBufferPointer { $0.baseAddress }

        out.removeAll()
        fill()
        XCTAssertEqual(Array(out.slice), [1, 2, 3, 4, 5])
        XCTAssertEqual(
            out.storage.withUnsafeBufferPointer { $0.baseAddress },
            address,
            "a refill must not move the buffer"
        )

        var wide = ReusedBuffer<Int64>(zero: 0)
        let zigzagged: [UInt8] = [0x02, 0x04, 0x01]
        zigzagged.withUnsafeBytes { raw in wide.append(atMost: raw.count) { PackedVarints.zigzag(raw, into: $0) } }
        XCTAssertEqual(Array(wide.slice), [1, 2, -1])
        wide.removeAll()
        zigzagged.withUnsafeBytes { raw in
            wide.append(atMost: raw.count) { PackedVarints.zigzagSums(raw, after: 0, into: $0) }
        }
        XCTAssertEqual(Array(wide.slice), [1, 3, 2], "each a step from the one before")
    }
}
