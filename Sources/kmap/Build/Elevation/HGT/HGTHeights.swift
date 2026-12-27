import CVector

/// Heights as a .hgt tile stores them: whole metres in big-endian Int16, 0 for a hole.
enum HGTHeights {
    /// Rounded half away from 0, as gdal_translate does. Nil for one that is not finite.
    @inline(__always)
    static func metres(_ height: Double) -> Int16? {
        guard height.isFinite else { return nil }
        return Int16(min(max(height, Double(Int16.min)), Double(Int16.max)).rounded(.toNearestOrAwayFromZero))
    }

    /// Returns how many are not holes. `nodata` is a hole.
    static func store(
        _ heights: UnsafePointer<Float>,
        count: Int,
        nodata: Float?,
        into out: UnsafeMutablePointer<UInt8>
    ) -> Int {
        let stored = kmap_heights_f32(heights, count, nodata ?? 0, nodata == nil ? 0 : 1, out)
        if stored >= 0 { return Int(stored) }
        return plainStore(count: count, into: out) { heights[$0] == nodata ? nil : Double(heights[$0]) }
    }

    static func store(_ heights: UnsafePointer<Double>, count: Int, into out: UnsafeMutablePointer<UInt8>) -> Int {
        let stored = kmap_heights_f64(heights, count, out)
        if stored >= 0 { return Int(stored) }
        return plainStore(count: count, into: out) { heights[$0] }
    }

    /// A height at a time, where there is no vector code.
    static func plainStore(
        count: Int,
        into out: UnsafeMutablePointer<UInt8>,
        height: (Int) -> Double?
    ) -> Int {
        var stored = 0
        for i in 0..<count {
            var value: Int16 = 0
            if let known = height(i).flatMap(metres) {
                value = known
                stored += 1
            }
            out[i * 2] = UInt8(truncatingIfNeeded: value >> 8)
            out[i * 2 + 1] = UInt8(truncatingIfNeeded: value)
        }
        return stored
    }
}
