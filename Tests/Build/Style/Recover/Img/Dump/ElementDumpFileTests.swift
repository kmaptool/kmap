import XCTest

@testable import kmap

final class ElementDumpFileTests: XCTestCase {
    /// The dump is binary: kind byte, type, vertex count, then 24-bit map unit pairs,
    /// little-endian.
    func testTheDumpParses() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("dump-\(UUID().uuidString.prefix(6)).bin")
        defer { try? FileManager.default.removeItem(at: file) }

        var bytes: [UInt8] = []
        func put(_ value: Int32) {
            for shift in stride(from: 0, to: 32, by: 8) {
                bytes.append(UInt8(truncatingIfNeeded: value >> Int32(shift)))
            }
        }
        func element(_ kind: UInt8, _ type: Int32, _ points: [(Double, Double)]) {
            bytes.append(kind)
            put(type)
            put(Int32(points.count))
            for (lat, lon) in points {
                put(GarminGrid.unit(lat))
                put(GarminGrid.unit(lon))
            }
        }
        element(
            1,
            0x10804,
            [
                (54.4644210, 19.6596690), (54.4644000, 19.6599050),
                (54.4638420, 19.6596910)
            ]
        )
        element(2, 0x52, [(54.4748930, 19.6929930), (54.4748280, 19.6918990)])
        element(0, 0x6417, [(54.4533060, 19.9612780)])
        try FileTools.write(Data(bytes), to: file)

        let dump = try ElementDumpFile(url: file).read()
        XCTAssertEqual(dump.count, 3)
        XCTAssertEqual(dump.elements[0].kind, .line)
        XCTAssertEqual(dump.elements[0].type, 0x10804)
        XCTAssertEqual(dump.chain(0).count, 3)
        XCTAssertEqual(
            dump.chain(0).first,
            GarminGrid.cell(lat: 54.4644210, lon: 19.6596690),
            "the cell a coordinate lands on is the same one the ground uses"
        )
        XCTAssertEqual(dump.elements[2].kind, .point)
        XCTAssertEqual(dump.chain(2).count, 1)
    }

    func testAHalfWrittenDumpStopsWhereItStops() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("dump-\(UUID().uuidString.prefix(6)).bin")
        defer { try? FileManager.default.removeItem(at: file) }
        var bytes: [UInt8] = [1]
        bytes += [0x04, 0x08, 0x01, 0x00]  // type
        bytes += [0x03, 0x00, 0x00, 0x00]  // 3 vertices promised
        bytes += [UInt8](repeating: 0x11, count: 8)  // 1 delivered
        try FileTools.write(Data(bytes), to: file)
        XCTAssertEqual(try ElementDumpFile(url: file).read().count, 0)
    }
}
