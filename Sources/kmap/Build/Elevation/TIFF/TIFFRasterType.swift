/// The place of the tiepoint: the corner of a cell or the sample itself.
enum TIFFRasterType: Int {
    case area = 1
    case point = 2

    private static let key = 1025
    /// Header and entries are 4 numbers each.
    private static let entry = 4

    /// Area, where the GeoKey directory does not have it.
    init(geoKeys keys: [Double]) {
        guard keys.count >= Self.entry, keys[3].isFinite else {
            self = .area
            return
        }
        let entries = min(Int(min(max(keys[3], 0), 65536)), keys.count / Self.entry - 1)
        let values = (0..<entries).compactMap { entry -> Int? in
            let at = (entry + 1) * Self.entry
            return Int(exactly: keys[at]) == Self.key ? Int(exactly: keys[at + 3]) : nil
        }
        self = values.last.flatMap(TIFFRasterType.init(rawValue:)) ?? .area
    }
}
