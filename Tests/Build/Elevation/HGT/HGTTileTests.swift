import XCTest

@testable import kmap

final class HGTTileTests: XCTestCase {
    private let side = HGTGrid.threeArcSeconds.side

    func testARowIsStoredAsInTheFile() {
        var tile = HGTTile(.threeArcSeconds)
        XCTAssertEqual(tile.set(row: 3, (0..<side).map { $0 == 4 ? 258 : .nan }), 1)
        XCTAssertEqual(tile.sample(3 * side + 4), UInt16(258).bigEndian)
        tile.set(3 * side + 4, UInt16(772).bigEndian)
        XCTAssertEqual(Array(tile.bytes[(3 * side + 4) * 2..<(3 * side + 5) * 2]), [3, 4])
    }

    func testTheSlopeIsFromTheEdgeInwards() {
        var tile = HGTTile(.threeArcSeconds)
        for (edge, i) in [(HGTEdge.east, 9), (.west, 9), (.south, 9), (.north, 9)] {
            tile.set(edge.node(i, tile.grid, inwards: 0), UInt16(bitPattern: Int16(-100)).bigEndian)
            tile.set(edge.node(i, tile.grid, inwards: 4), UInt16(300).bigEndian)
            let slope = (0...4).map { Int16(bitPattern: UInt16(bigEndian: tile.slope(edge, i, line: $0, of: 4))) }
            XCTAssertEqual(slope, [-100, 0, 100, 200, 300], "\(edge)")
        }
    }

    func testAFileOfAnotherSizeIsNoTile() throws {
        let file = try scratchFolder().appendingPathComponent("N44E033.hgt")
        try FileTools.write(Data(count: HGTGrid.threeArcSeconds.bytes), to: file)
        XCTAssertNotNil(HGTTile(file, .threeArcSeconds))
        XCTAssertNil(HGTTile(file, .oneArcSecond))
    }
}
