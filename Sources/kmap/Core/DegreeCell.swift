import Foundation

/// A cell of 1 deg, known by its south-west corner. Elevation tiles are named after it.
struct DegreeCell: Hashable, Sendable {
    /// Characters in a name.
    static let nameLength = 7

    let lat: Int
    let lon: Int

    init(lat: Int, lon: Int) {
        self.lat = lat
        self.lon = lon
    }

    /// The cell a place is in. 180 E is 180 W.
    init(holding lat: Double, _ lon: Double) {
        self.init(lat: Int(lat.rounded(.down)), lon: Self.wrapped(Int(lon.rounded(.down))))
    }

    /// The cell a file name begins with.
    init?(file: String) {
        self.init(name: String(file.prefix(Self.nameLength)))
    }

    /// From `N44E033`, in either case. Nil off the globe.
    init?(name: String) {
        let letters = Array(name.uppercased().utf8)
        guard letters.count == Self.nameLength,
            let north = Self.sign(letters[0], positive: "N", negative: "S"),
            let east = Self.sign(letters[3], positive: "E", negative: "W"),
            let lat = Self.number(letters[1...2]), let lon = Self.number(letters[4...6])
        else { return nil }
        self.init(lat: north * lat, lon: east * lon)
        guard (-90..<90).contains(self.lat), (-180..<180).contains(self.lon) else { return nil }
    }

    /// `N44E033`.
    var name: String {
        String(format: "%@%02d%@%03d", lat < 0 ? "S" : "N", abs(lat), lon < 0 ? "W" : "E", abs(lon))
    }

    /// `N44E033.hgt`.
    var tileName: String { name + ".hgt" }

    /// The cell some cells away. East of 179 E is 180 W.
    func offset(north: Int, east: Int) -> DegreeCell {
        DegreeCell(lat: lat + north, lon: Self.wrapped(lon + east))
    }

    private static func wrapped(_ lon: Int) -> Int { lon >= 180 ? lon - 360 : lon < -180 ? lon + 360 : lon }

    private static func sign(_ letter: UInt8, positive: Unicode.Scalar, negative: Unicode.Scalar) -> Int? {
        switch letter {
        case UInt8(ascii: positive): 1
        case UInt8(ascii: negative): -1
        default: nil
        }
    }

    private static func number(_ digits: ArraySlice<UInt8>) -> Int? {
        let zero = UInt8(ascii: "0")
        guard digits.allSatisfy({ (zero...zero + 9).contains($0) }) else { return nil }
        return digits.reduce(0) { $0 * 10 + Int($1 - zero) }
    }
}
