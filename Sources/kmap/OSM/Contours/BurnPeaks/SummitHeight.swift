import Foundation

/// The heights of summits in OSM, in metres.
enum SummitHeight {
    static let range = Double(HGTVoid.highest)...9000.0

    /// Of `ele`. A number too high for metres is in feet: no summit is 14,505 m high. Nil for what
    /// is no height, or not in `range`. A wrong unit in the range is refused by the terrain later.
    static func metres(_ raw: String?) -> Double? {
        parse(raw, inFeet: false)
    }

    /// Of `ele:ft`, on some American summits in place of `ele`.
    static func metres(feet raw: String?) -> Double? {
        parse(raw, inFeet: true)
    }

    private static func parse(_ raw: String?, inFeet: Bool) -> Double? {
        guard let written = raw.flatMap(WrittenHeight.init) else { return nil }
        let isInFeet =
            inFeet || written.isInFeet
            || (written.value > range.upperBound && written.metresFromFeet <= range.upperBound)
        let height = isInFeet ? written.metresFromFeet : written.value
        return range.contains(height) ? height : nil
    }
}
