import Foundation

/// The section of a type that is not shown.
enum EmptySection {
    /// - Parameter labels: the `String=` lines, for the lists of the device. None is shown on the map.
    static func lines(_ kind: MapElementKind, _ code: Int, labels: [String] = []) -> [String] {
        // The pattern of a line is 32 pixels long.
        let (width, height) = kind == .line ? (32, 1) : (8, 8)
        let clear = "\"" + String(repeating: "#", count: width) + "\""
        return [
            kind.typSection, "Type=" + TypeMeaning.hex(code),
            "Xpm=\"\(width) \(height) 2 1\"", "\"! c #000000\"", "\"# c none\""
        ] + [String](repeating: clear, count: height) + labels + ["FontStyle=NoLabel", "[end]"]
    }
}
