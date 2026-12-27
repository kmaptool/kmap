import Foundation

/// The `.poly` format of osmosis: a line with a name, then for each ring its name, a line per point
/// and `END`, and `END` once more. The name of a hole begins with `!`.
enum PolyFile {
    private static let end = "END", hole = "!"
    /// An outline across the 180th meridian may run past it.
    private static let longitudes = -360.0...360.0, latitudes = -90.0...90.0

    /// Nil without a ring that adds ground or with a point that is no place, and for a file cut
    /// short.
    static func outline(_ text: String) -> RegionOutline? {
        var rings: [OutlineRing] = []
        var current: OutlineRing?
        // By `TextLines`: CR LF of a file saved on Windows is 1 Character.
        let lines = TextLines.of(text).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var isWhole = false
        for line in lines.dropFirst() where !isWhole {
            if line == end {
                isWhole = current == nil
                if let ring = current, ring.points.count >= OutlineRing.fewestPoints { rings.append(ring) }
                current = nil
            } else if current == nil {
                current = OutlineRing(isHole: line.hasPrefix(hole), points: [])
            } else {
                guard let point = point(line) else { return nil }
                current?.points.append(point)
            }
        }
        return isWhole && rings.contains { !$0.isHole } ? RegionOutline(rings: rings) : nil
    }

    /// Every ring is closed.
    static func text(name: String, rings: [[OutlineRing.Point]]) -> String {
        var text = "\(name)\n"
        for (index, points) in rings.enumerated() {
            text += "\(index + 1)\n"
            for point in points { text += "   \(point.lon) \(point.lat)\n" }
            if let first = points.first, let last = points.last, first != last {
                text += "   \(first.lon) \(first.lat)\n"
            }
            text += "\(end)\n"
        }
        return text + "\(end)\n"
    }

    private static func point(_ line: String) -> OutlineRing.Point? {
        let numbers = line.split(whereSeparator: \.isWhitespace).prefix(2).compactMap { Double($0) }
        guard numbers.count == 2, longitudes.contains(numbers[0]), latitudes.contains(numbers[1]) else { return nil }
        return (numbers[0], numbers[1])
    }
}
