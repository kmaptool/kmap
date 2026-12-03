import Foundation

/// A ring node's place and the file it came from, packed into 1 word.
struct RingPlace: Equatable {
    static let mostFiles = (1 << 14) - 1

    private static let offset = Int64(MapUnits.halfCircle)
    private static let bits: UInt64 = 25
    private static let mask: UInt64 = (1 << bits) - 1

    var point: MapPoint
    var file: Int

    init(point: MapPoint, file: Int) {
        self.point = point
        self.file = file
    }

    /// Nil for a free slot.
    init?(word: UInt64) {
        guard word != 0 else { return nil }
        point = MapPoint(
            lat: Int32(Int64((word >> Self.bits) & Self.mask) - Self.offset),
            lon: Int32(Int64(word & Self.mask) - Self.offset)
        )
        file = Int(word >> (2 * Self.bits)) - 1
    }

    /// Never 0: files count from 1 in it.
    var word: UInt64 {
        precondition(abs(Int64(point.lat)) <= Self.offset && abs(Int64(point.lon)) <= Self.offset, "outside map units")
        precondition(file >= 0 && file < Self.mostFiles, "too many files")
        let lat = UInt64(Int64(point.lat) + Self.offset), lon = UInt64(Int64(point.lon) + Self.offset)
        return UInt64(file + 1) << (2 * Self.bits) | lat << Self.bits | lon
    }
}
