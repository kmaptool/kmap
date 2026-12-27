import Foundation

/// A tile of the coastline data: 2^15 units of a map a side, 2^24 of which are 360 deg. Counted
/// from the equator and from Greenwich.
struct CoastTile: Hashable {
    private static let units = 1 << 15
    private static let tilesRound = 1 << 9

    let north: Int
    let east: Int

    init(north: Int, east: Int) {
        self.north = north
        self.east = east
    }

    /// From its south-west corner in units, such as `-1015808_1048576`.
    init?(corner: some Collection<UInt8>) {
        guard let line = corner.firstIndex(of: UInt8(ascii: "_")),
            let north = Self.number(corner[..<line]),
            let east = Self.number(corner[corner.index(after: line)...])
        else { return nil }
        self.init(north: north / Self.units, east: east / Self.units)
    }

    static func over(_ cell: DegreeCell) -> [CoastTile] {
        over(cell.lat).flatMap { north in over(cell.lon).map { CoastTile(north: north, east: $0) } }
    }

    /// Nil also past the earth.
    @inline(__always)
    private static func number(_ text: some Collection<UInt8>) -> Int? {
        let isNegative = text.first == UInt8(ascii: "-"), digits = text.dropFirst(isNegative ? 1 : 0)
        guard !digits.isEmpty else { return nil }
        var number = 0
        for byte in digits {
            guard byte >= UInt8(ascii: "0"), byte <= UInt8(ascii: "9") else { return nil }
            number = number * 10 + Int(byte - UInt8(ascii: "0"))
            if number > units * tilesRound { return nil }
        }
        return isNegative ? -number : number
    }

    private static func over(_ degree: Int) -> Range<Int> {
        func tile(_ degree: Int) -> Double { Double(degree * tilesRound) / 360 }
        return Int(tile(degree).rounded(.down))..<Int(tile(degree + 1).rounded(.up))
    }
}
