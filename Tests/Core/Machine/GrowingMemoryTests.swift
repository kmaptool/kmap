import XCTest

@testable import kmap

final class GrowingMemoryTests: XCTestCase {
    func testNumbersStayWhereTheyWerePutWhileTheMemoryGrows() {
        var memory = GrowingMemory<Int32>()
        for number in 0..<Int32(1000) { memory.append(number) }
        memory.take(atMost: 500) { out in
            for at in 0..<3 { out[at] = Int32(1000 + at) }
            return 3
        }
        XCTAssertEqual(memory.count, 1003)
        memory.trim()
        XCTAssertEqual((0..<1003).map { memory.start[$0] }, (0..<1003).map { Int32($0) })
        memory.append(7)
        XCTAssertEqual(memory.start[1003], 7, "after a trim it grows again")
    }

    func testNoNumbersAreTrimmedToo() {
        var memory = GrowingMemory<UInt8>(capacity: 0)
        memory.trim()
        XCTAssertEqual(memory.count, 0)
    }

    func testTheNumbersBeginACacheLineAtEverySize() {
        // Small blocks of memory move at almost every size.
        var held: [UnsafeMutableRawPointer] = []
        defer { held.forEach { free($0) } }
        var bytes = GrowingMemory<UInt8>(), ids = GrowingMemory<Int64>(capacity: 3)
        for number in 0..<5000 {
            bytes.append(UInt8(truncatingIfNeeded: number))
            ids.append(Int64(number))
            if number % 7 == 0 {
                bytes.trim()
                ids.trim()
                held.append(malloc(number % 90 + 1)!)
            }
            XCTAssertEqual(Int(bitPattern: bytes.start) % GrowingMemory<UInt8>.line, 0)
            XCTAssertEqual(Int(bitPattern: ids.start) % GrowingMemory<Int64>.line, 0)
        }
        for number in 0..<5000 {
            XCTAssertEqual(bytes.start[number], UInt8(truncatingIfNeeded: number))
            XCTAssertEqual(ids.start[number], Int64(number))
        }
    }
}
