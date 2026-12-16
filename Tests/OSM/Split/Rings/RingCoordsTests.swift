import XCTest

@testable import kmap

final class RingCoordsTests: XCTestCase {
    func testTheTableAnswersForEveryNodePutAndForNoOther() {
        var ids: [Int64] = []
        var id: Int64 = 100
        for step in 0..<10_007 {
            id += Int64(1 + (step * 7) % 13)
            ids.append(id)
        }
        let table = RingCoords(ids: ids)
        for (rank, id) in ids.enumerated() where rank % 3 != 0 {
            table.put(MapPoint(lat: Int32(truncatingIfNeeded: id), lon: Int32(rank)), at: rank, file: 0)
        }
        for (rank, id) in ids.enumerated() {
            if rank % 3 == 0 {
                XCTAssertNil(table[id], "node \(id) was never put")
            } else {
                XCTAssertEqual(table[id]?.lat, Int32(truncatingIfNeeded: id))
                XCTAssertEqual(table[id]?.lon, Int32(rank))
            }
            XCTAssertNil(table[id + 1].flatMap { _ in ids.contains(id + 1) ? nil : 1 }, "an id between 2 held")
        }
        XCTAssertNil(table[0])
        XCTAssertNil(table[ids[0] - 1])
        XCTAssertNil(table[id + 1])
        XCTAssertNil(table[Int64.max])
        XCTAssertNil(table[Int64.min])
    }

    func testTheFirstPlaceOfANodeStands() {
        let table = RingCoords(ids: [5, 9])
        table.put(MapPoint(lat: 1, lon: 2), at: 1, file: 0)
        table.put(MapPoint(lat: 7, lon: 8), at: 1, file: 0)
        XCTAssertEqual(table[9]?.lat, 1)
        XCTAssertEqual(table[9]?.lon, 2)
        XCTAssertNil(table[5])
        XCTAssertNil(RingCoords(ids: [])[5])
    }

    func testAnEarlierFileStandsAndOnlyTheSameFileConflicts() {
        let table = RingCoords(ids: [5, 9])
        table.put(MapPoint(lat: 1, lon: 2), at: 1, file: 0)
        // Another file, another place.
        table.put(MapPoint(lat: 7, lon: 8), at: 1, file: 1)
        XCTAssertFalse(table.takeConflict())
        // The same file and place.
        table.put(MapPoint(lat: 1, lon: 2), at: 1, file: 0)
        XCTAssertFalse(table.takeConflict())
        XCTAssertEqual(table[9]?.lat, 1)
        // The same file, another place.
        table.put(MapPoint(lat: 3, lon: 4), at: 1, file: 0)
        XCTAssertTrue(table.takeConflict())
        XCTAssertFalse(table.takeConflict(), "asked once")
    }

    func testAFileReadAgainSettlesAsOneReaderInOrderDid() {
        let table = RingCoords(ids: [5, 9])
        table.put(MapPoint(lat: 1, lon: 1), at: 0, file: 0)
        table.put(MapPoint(lat: 2, lon: 2), at: 1, file: 1)
        table.forget(file: 1)
        XCTAssertNil(table[9], "the file's own places are gone")
        XCTAssertEqual(table[5]?.lat, 1, "another file's stay")
        table.forget(file: 0)
        XCTAssertNil(table[5])
        table.put(MapPoint(lat: 1, lon: 1), at: 0, file: 0)
        // 1 input.
        table.settle(MapPoint(lat: 3, lon: 3), at: 1, file: 1, lastStands: true)
        table.settle(MapPoint(lat: 4, lon: 4), at: 1, file: 1, lastStands: true)
        XCTAssertEqual(table[9]?.lat, 4)
        // Several.
        table.forget(file: 1)
        table.settle(MapPoint(lat: 3, lon: 3), at: 1, file: 1, lastStands: false)
        table.settle(MapPoint(lat: 4, lon: 4), at: 1, file: 1, lastStands: false)
        table.settle(MapPoint(lat: 6, lon: 6), at: 0, file: 1, lastStands: false)
        XCTAssertEqual(table[9]?.lat, 3)
        XCTAssertEqual(table[5]?.lat, 1)
    }
}
