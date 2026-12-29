/// The header of a TRE, the subfile of a tile with its bounds.
enum TreHeader {
    /// The shortest with the bounds.
    static let leastBytes = 0x21

    /// The bounds are at 0x15: north, east, south, west. Nil where this is not a TRE.
    static func box(_ header: [UInt8]) -> BBox? {
        guard header.count >= leastBytes, header[2..<12].elementsEqual("GARMIN TRE".utf8),
            let north = signed24(header, at: 0x15), var east = signed24(header, at: 0x18),
            let south = signed24(header, at: 0x1B), let west = signed24(header, at: 0x1E)
        else { return nil }
        // An east edge not east of the west edge wraps past 180 deg.
        if east <= west { east += 1 << 24 }
        return BBox(
            minLon: MapUnits.degrees(west),
            minLat: MapUnits.degrees(south),
            maxLon: MapUnits.degrees(east),
            maxLat: MapUnits.degrees(north)
        )
    }

    /// Little-endian.
    static func signed24(_ bytes: [UInt8], at offset: Int) -> Int32? {
        guard offset + 2 < bytes.count else { return nil }
        let value = Int32(bytes[offset]) | Int32(bytes[offset + 1]) << 8 | Int32(bytes[offset + 2]) << 16
        return value & 0x80_0000 != 0 ? value - (1 << 24) : value
    }
}
