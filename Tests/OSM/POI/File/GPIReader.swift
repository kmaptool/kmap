import XCTest

@testable import kmap

/// Reads a `.gpi` back. Fails where a size, a box or a tag does not fit what is there.
struct GPIReader {
    private struct Record {
        /// Without the records at the end.
        let own: Range<Int>
        let records: Range<Int>
    }

    private(set) var name = ""
    private(set) var codePage = 0
    private(set) var category: [UInt8] = []
    private(set) var groups: [[GPIPoint]] = []
    private(set) var bitmaps = 0
    private let bytes: [UInt8]

    init(_ data: Data) throws {
        bytes = [UInt8](data)
        var at = 0
        let header = try record(&at, 0), length = number(header.own.lowerBound + 14, 2)
        XCTAssertEqual(16 + length, header.own.count)
        name = String(decoding: bytes[header.own].dropFirst(16), as: UTF8.self)
        codePage = number(try record(&at, 1).own.lowerBound + 8, 2)
        let category = try record(&at, 9)
        var inside = category.own.lowerBound
        self.category = try text(&inside)
        while inside < category.own.upperBound { groups.append(try group(try record(&inside, 8))) }
        XCTAssertEqual(inside, category.own.upperBound)
        inside = category.records.lowerBound
        while inside < category.records.upperBound {
            _ = try record(&inside, 5)
            bitmaps += 1
        }
        XCTAssertEqual(bytes[at...], [0xff, 0xff, 0, 0, 0, 0, 0, 0])
    }

    private func group(_ record: Record) throws -> [GPIPoint] {
        let box = (0..<4).map { signed(record.own.lowerBound + 4 * $0) }
        XCTAssertEqual(record.own.count, 23)
        var points: [GPIPoint] = [], at = record.records.lowerBound
        while at < record.records.upperBound { points.append(try point(try self.record(&at, 2))) }
        XCTAssertEqual(at, record.records.upperBound)
        let lats = points.map { GPIPoint.semicircles($0.lat) }, lons = points.map { GPIPoint.semicircles($0.lon) }
        XCTAssertEqual(box, [lats.max(), lons.max(), lats.min(), lons.min()])
        return points
    }

    private func point(_ record: Record) throws -> GPIPoint {
        let lat = signed(record.own.lowerBound), lon = signed(record.own.lowerBound + 4)
        var at = record.own.lowerBound + 11
        let name = try text(&at)
        XCTAssertEqual(at, record.own.upperBound)
        at = record.records.lowerBound
        if number(at, 2) == 4 { _ = try self.record(&at, 4) }
        let described = try self.record(&at, 10)
        XCTAssertEqual(at, record.records.upperBound)
        at = described.own.lowerBound
        let description = try text(&at)
        XCTAssertEqual(at, described.own.upperBound)
        let degrees = { (units: Int32) in Double(units) * 180 / 2_147_483_648 }
        return GPIPoint(lat: degrees(lat), lon: degrees(lon), name: name, description: description)
    }

    private func record(_ at: inout Int, _ tag: Int) throws -> Record {
        XCTAssertEqual(number(at, 2), tag)
        let isNested = number(at + 2, 2) == 8, size = number(at + 4, 4)
        let start = at + (isNested ? 12 : 8), own = isNested ? number(at + 8, 4) : size
        let end = start + size
        guard own <= size, end <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
        at = end
        return Record(own: start..<start + own, records: start + own..<end)
    }

    private func text(_ at: inout Int) throws -> [UInt8] {
        let size = number(at, 4), length = number(at + 6, 2)
        XCTAssertEqual(size, 4 + length)
        XCTAssertEqual(Array(bytes[at + 4..<at + 6]), Array("EN".utf8))
        let start = at + 8
        guard start + length <= bytes.count else { throw CocoaError(.fileReadCorruptFile) }
        at = start + length
        return Array(bytes[start..<at])
    }

    private func number(_ at: Int, _ count: Int) -> Int {
        (0..<count).reduce(0) { $0 | (at + $1 < bytes.count ? Int(bytes[at + $1]) << (8 * $1) : 0) }
    }

    private func signed(_ at: Int) -> Int32 { Int32(truncatingIfNeeded: number(at, 4)) }
}
