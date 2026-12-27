import Foundation

/// A point of a `.gpi`. The texts are in the code page of the file.
struct GPIPoint {
    var lat: Double
    var lon: Double
    var name: [UInt8]
    /// Empty takes the name, as a device shows something either way.
    var description: [UInt8]

    /// In the units of Garmin, 2^32 to the circle. Past 180 deg they go on from -180.
    static func semicircles(_ degrees: Double) -> Int32 {
        Int32(truncatingIfNeeded: Int64((degrees * (2147483648.0 / 180.0)).rounded()))
    }

    /// In the order of the bytes, as a device has it, and as given where the names are the same.
    static func sorted(_ points: [GPIPoint]) -> [GPIPoint] {
        points.enumerated()
            .sorted { a, b in
                a.element.name == b.element.name
                    ? a.offset < b.offset : a.element.name.lexicographicallyPrecedes(b.element.name)
            }
            .map(\.element)
    }
}
