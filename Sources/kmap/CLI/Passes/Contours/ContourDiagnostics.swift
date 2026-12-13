import Foundation

struct ContourDiagnostics {
    /// A smaller cross product is floating-point noise.
    private static let straightBelow = 1e-12

    let lines: [Contours.Line]
    let grid: Contours.Grid
    let step: Int
    let flatness: Double

    func dumpPaths(to url: URL) throws {
        var text = ""
        for line in lines {
            text += "\(line.elevation)"
            for point in line.points {
                text += String(format: " %.10f %.10f", point.lat, point.lon)
            }
            text += "\n"
        }
        try FileTools.write(text, to: url)
    }

    /// The largest distance of a point dropped by the tidying from the line.
    func reportDeviation() -> JSONValue {
        var worst = 0.0
        var tracer = Contours(grid: grid, step: step)
        tracer.flatness = 0
        for line in Contours.split(tracer.trace()) where line.points.count > 2 {
            for i in 1..<(line.points.count - 1) {
                let a = line.points[i - 1], b = line.points[i], c = line.points[i + 1]
                let cross = (c.lon - a.lon) * (b.lat - a.lat) - (c.lat - a.lat) * (b.lon - a.lon)
                let span = ((c.lat - a.lat) * (c.lat - a.lat) + (c.lon - a.lon) * (c.lon - a.lon)).squareRoot()
                guard span > 0 else { continue }
                let off = abs(cross) / span
                if off < flatness { worst = max(worst, off) }
            }
        }
        CLILog.line(
            String(
                format: "largest deviation of a removed point: %.3e degrees (%.6f mm)",
                worst,
                worst * RoadRepair.metresPerDegree * 1000
            )
        )
        return .double(worst)
    }

    /// The points the tidying could still have dropped, and the lengths of the segments.
    func reportCollinearity() -> JSONValue {
        var checked = 0, flat = 0
        var segments: [Double] = []
        for line in lines {
            for i in 1..<(max(1, line.points.count - 1)) where line.points.count > 2 {
                let a = line.points[i - 1], b = line.points[i], c = line.points[i + 1]
                let cross = (b.lon - a.lon) * (c.lat - a.lat) - (b.lat - a.lat) * (c.lon - a.lon)
                checked += 1
                if abs(cross) < Self.straightBelow { flat += 1 }
            }
            segments += segmentLengths(of: line)
        }
        guard !segments.isEmpty else {
            CLILog.line("no segments to measure")
            return .null
        }
        segments.sort()
        let median = segments[segments.count / 2]
        let shortShare = Double(segments.filter { $0 < 1 }.count) / Double(segments.count)
        CLILog.line(
            String(
                format: "%d triple(s), %d collinear (%.2f%%); segment median %.2f m, share under 1 m %.1f%%",
                checked,
                flat,
                100.0 * Double(flat) / Double(max(1, checked)),
                median,
                100.0 * shortShare
            )
        )
        return [
            "triples": .int(checked), "collinear": .int(flat),
            "medianMetres": .double(median), "shareUnder1Metre": .double(shortShare)
        ]
    }

    func reportLengths() -> JSONValue {
        var byLevel: [Int: Double] = [:]
        for line in lines {
            byLevel[line.elevation, default: 0] += segmentLengths(of: line).reduce(0, +)
        }
        let levels = byLevel.sorted { $0.key < $1.key }
        for (level, metres) in levels { CLILog.line(String(format: "LEN %d %.1f", level, metres)) }
        return .array(levels.map { ["elevation": .int($0.key), "metres": .double($0.value)] })
    }

    func reportPerLevel() -> JSONValue {
        var byLevel: [Int: (lines: Int, closed: Int)] = [:]
        for line in lines {
            byLevel[line.elevation, default: (0, 0)].lines += 1
            if line.closed { byLevel[line.elevation, default: (0, 0)].closed += 1 }
        }
        let levels = byLevel.sorted { $0.key < $1.key }
        for (level, count) in levels { CLILog.line("  \(level) m: \(count.lines) \(count.closed)") }
        return .array(
            levels.map {
                ["elevation": .int($0.key), "lines": .int($0.value.lines), "closed": .int($0.value.closed)]
            }
        )
    }

    /// In metres, on a plane at the latitude of each segment.
    private func segmentLengths(of line: Contours.Line) -> [Double] {
        zip(line.points, line.points.dropFirst()).map { a, b in
            let kx = RoadRepair.metresPerDegree * cos(a.lat * .pi / 180)
            let dx = (b.lon - a.lon) * kx, dy = (b.lat - a.lat) * RoadRepair.metresPerDegree
            return (dx * dx + dy * dy).squareRoot()
        }
    }
}
