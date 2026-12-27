import Foundation

struct ContourLine {
    /// Fewer are not a line.
    static let fewestPoints = 2
    /// Of a way, as in pyhgtmap.
    static let mostPoints = 2000

    var elevation: Int
    var points: [(lat: Double, lon: Double)]
    var closed: Bool

    /// The line in ways of `mostPoints` at most. Each begins with the last point of the one before,
    /// so they stay joined.
    var ways: [ContourLine] {
        guard points.count > Self.mostPoints else { return [self] }
        return stride(from: 0, to: points.count - 1, by: Self.mostPoints - 1).map { start in
            ContourLine(
                elevation: elevation,
                points: Array(points[start..<min(start + Self.mostPoints, points.count)]),
                closed: false
            )
        }
    }
}
