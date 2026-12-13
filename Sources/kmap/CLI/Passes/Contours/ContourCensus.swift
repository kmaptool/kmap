import Foundation

struct ContourCensus {
    let lines: Int
    let vertices: Int
    let closed: Int
    let levels: Int
    /// Points equal to the one before them.
    let repeated: Int
    let longest: Int

    init(of traced: [Contours.Line]) {
        lines = traced.count
        vertices = traced.reduce(0) { $0 + $1.points.count }
        closed = traced.filter(\.closed).count
        levels = Set(traced.map(\.elevation)).count
        longest = traced.map(\.points.count).max() ?? 0
        repeated = traced.reduce(0) { sum, line in
            sum + zip(line.points, line.points.dropFirst()).filter { $0.lat == $1.lat && $0.lon == $1.lon }.count
        }
    }

    var line: String {
        "lines \(lines), vertices \(vertices), closed \(closed),"
            + " levels \(levels), repeated \(repeated), longest \(longest)"
    }

    func asData(step: Int, seconds: Double, measured: [String: JSONValue] = [:]) -> JSONValue {
        .object(
            measured.merging([
                "lines": .int(lines), "vertices": .int(vertices),
                "closed": .int(closed), "levels": .int(levels),
                "repeated": .int(repeated), "longest": .int(longest),
                "step": .int(step), "seconds": .double(seconds)
            ]) { $1 }
        )
    }
}
