import Foundation

struct ContourDiagnostics {
    let lines: [ContourLine]
    /// That the lines are of.
    let tracer: ContourTracer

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

    /// The largest distance of a point dropped by the tidying from the line without it.
    func reportDeviation() -> JSONValue {
        var untidy = tracer
        untidy.tidy = false
        let worst = untidy.trace().map { deviation($0.points) }.max() ?? 0
        CLILog.line(
            String(
                format: "largest deviation of a removed point: %.3e degrees (%.6f mm)",
                worst,
                worst * GroundMetres.perDegree * 1000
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
                var tidying = LineTidying(flatness: tracer.flatness)
                for point in line.points[i - 1...i + 1] { tidying.add(point) }
                checked += 1
                if tidying.points.count < 3 { flat += 1 }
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
    private func segmentLengths(of line: ContourLine) -> [Double] {
        zip(line.points, line.points.dropFirst()).map { a, b in
            GroundMetres.distance(a.lat, a.lon, b.lat, b.lon, GroundMetres.perLonDegree(at: a.lat))
        }
    }

    /// In degrees. The kept points are some of all of them, in the same order.
    private func deviation(_ all: [(lat: Double, lon: Double)]) -> Double {
        var tidying = LineTidying(flatness: tracer.flatness)
        for point in all { tidying.add(point) }
        let kept = tidying.points
        var worst = 0.0, at = 0
        for point in all {
            if at + 1 < kept.count, point == kept[at + 1] { at += 1 }
            guard at + 1 < kept.count, point != kept[at] else { continue }
            worst = max(worst, Self.distance(point, from: kept[at], to: kept[at + 1]))
        }
        return worst
    }

    private static func distance(
        _ point: (lat: Double, lon: Double),
        from a: (lat: Double, lon: Double),
        to b: (lat: Double, lon: Double)
    ) -> Double {
        let lat = b.lat - a.lat, lon = b.lon - a.lon, square = lat * lat + lon * lon
        guard square > 0 else { return hypot(point.lat - a.lat, point.lon - a.lon) }
        let along = max(0, min(1, ((point.lat - a.lat) * lat + (point.lon - a.lon) * lon) / square))
        return hypot(point.lat - a.lat - along * lat, point.lon - a.lon - along * lon)
    }
}
