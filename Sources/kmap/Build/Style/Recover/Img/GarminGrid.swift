import Foundation

/// The grid of a compiled map: 24-bit units, about 2.4 m at the equator. Every vertex sits on it,
/// so an OSM node rounded onto it equals the map's vertex or does not.
enum GarminGrid {
    static let unitsPerDegree = Double(1 << 24) / 360.0
    static let degreesPerUnit = 360 / Double(1 << 24)
    static let turn = Int32(1 << 24)

    static let fullResolution = 24

    /// A 2-vertex way is 1 edge; a ring is a triangle and its closing vertex.
    static let edgeVertices = 2
    static let ringVertices = 4

    static func unit(_ degrees: Double) -> Int32 {
        Int32((degrees * unitsPerDegree).rounded())
    }

    static func cell(lat: Double, lon: Double) -> UInt64 {
        pack(latUnit: unit(lat), lonUnit: unit(lon))
    }

    static func pack(latUnit: Int32, lonUnit: Int32) -> UInt64 {
        UInt64(UInt32(bitPattern: latUnit)) << 32 | UInt64(UInt32(bitPattern: lonUnit))
    }

    static func area<Chain: RandomAccessCollection>(of cells: Chain) -> Double
    where Chain.Element == UInt64, Chain.Index == Int {
        guard cells.count >= ringVertices else { return 0 }
        var twice = 0.0
        var previous = cells[cells.startIndex + cells.count - 1]
        for cell in cells {
            let (lat, lon) = unpack(cell), (lastLat, lastLon) = unpack(previous)
            twice += lastLon * lat - lon * lastLat
            previous = cell
        }
        return abs(twice) / 2
    }

    /// The cell rounded to a zoomed-out lattice of 2^shift units. mkgmap rounds and its
    /// subdivisions sit on the lattice, so a ground node lands where the map put it.
    static func onLattice(_ cell: UInt64, shift: Int) -> UInt64 {
        guard shift > 0 else { return cell }
        let half = Int32(1 << (shift - 1))
        func snap(_ v: Int32) -> Int32 { ((v &+ half) >> shift) << shift }
        return pack(
            latUnit: snap(Int32(bitPattern: UInt32(cell >> 32))),
            lonUnit: snap(Int32(bitPattern: UInt32(cell & 0xFFFF_FFFF)))
        )
    }

    private static func unpack(_ cell: UInt64) -> (lat: Double, lon: Double) {
        (
            Double(Int32(bitPattern: UInt32(cell >> 32))),
            Double(Int32(bitPattern: UInt32(cell & 0xFFFF_FFFF)))
        )
    }
}
