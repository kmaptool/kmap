import Foundation

/// Cuts lines to a ground. A segment is looked up at steps of a cell at most: its ends may be on
/// the ground, and its middle not.
struct ContourClip<Ground: ContourGround> {
    private typealias Point = (lat: Double, lon: Double)

    /// A part of a line on the ground, and whether each end is a cut.
    private struct Piece {
        var points: [Point] = []
        var isFromCut = false, isToCut = false
    }

    let ground: Ground
    /// Halvings of a step for the place where the ground ends.
    var halvings = 0
    /// Metres. A shorter piece between 2 cuts is dropped. A piece with an end of the line is kept:
    /// at the edge of the degree its other half is next door.
    var shortest = 0.0

    /// Each line is its pieces on the ground. A closed line that is cut is open from then on.
    func clip(_ lines: [ContourLine]) -> [ContourLine] {
        lines.flatMap { line -> [ContourLine] in
            if isWhole(line.points) { return line.points.count >= ContourLine.fewestPoints ? [line] : [] }
            return pieces(of: line)
        }
    }

    private func isWhole(_ points: [(lat: Double, lon: Double)]) -> Bool {
        guard let first = points.first, keeps(first) else { return points.isEmpty }
        for (a, b) in zip(points, points.dropFirst()) {
            let steps = steps(from: a, to: b)
            for step in 1...steps where !keeps(place(step, of: steps, from: a, to: b)) { return false }
        }
        return true
    }

    private func pieces(of line: ContourLine) -> [ContourLine] {
        var pieces = pieces(of: line.points)
        // A closed line begins at any of its points, so its first piece goes on from the last one.
        if line.closed, pieces.count > 1, let first = pieces.first, !first.isFromCut, let last = pieces.last,
            !last.isToCut
        {
            pieces.removeLast()
            pieces[0] = Piece(points: last.points + first.points.dropFirst(), isFromCut: true, isToCut: true)
        }
        return pieces.compactMap { piece in
            guard piece.points.count >= ContourLine.fewestPoints,
                !(piece.isFromCut && piece.isToCut && Self.length(of: piece.points) < shortest)
            else { return nil }
            return ContourLine(elevation: line.elevation, points: piece.points, closed: false)
        }
    }

    private func pieces(of points: [Point]) -> [Piece] {
        var pieces: [Piece] = [], piece = Piece()
        func add(_ point: Point) {
            if let last = piece.points.last, last == point { return }
            piece.points.append(point)
        }
        guard var here = points.first else { return [] }
        var isOn = keeps(here)
        if isOn { add(here) }
        for end in points.dropFirst() {
            let start = here, steps = steps(from: start, to: end)
            for step in 1...steps {
                let next = place(step, of: steps, from: start, to: end), isNextOn = keeps(next)
                if isNextOn != isOn {
                    add(isOn ? edge(on: here, off: next) : edge(on: next, off: here))
                    if isOn {
                        piece.isToCut = true
                        pieces.append(piece)
                        piece = Piece()
                    } else {
                        piece.isFromCut = true
                    }
                }
                (here, isOn) = (next, isNextOn)
            }
            if isOn { add(end) }
        }
        if isOn { pieces.append(piece) }
        return pieces
    }

    private func keeps(_ point: Point) -> Bool { ground.keeps(lat: point.lat, lon: point.lon) }

    private func steps(from a: Point, to b: Point) -> Int {
        max(1, Int((max(abs(b.lat - a.lat), abs(b.lon - a.lon)) / ground.cell).rounded(.up)))
    }

    /// The last step is the end itself, and not a sum rounded near it.
    private func place(_ step: Int, of steps: Int, from a: Point, to b: Point) -> Point {
        if step == steps { return b }
        let share = Double(step) / Double(steps)
        return (a.lat + (b.lat - a.lat) * share, a.lon + (b.lon - a.lon) * share)
    }

    /// The last place on the ground between 2.
    private func edge(on: Point, off: Point) -> Point {
        var on = on, off = off
        for _ in 0..<halvings {
            let middle = ((on.lat + off.lat) / 2, (on.lon + off.lon) / 2)
            if keeps(middle) { on = middle } else { off = middle }
        }
        return on
    }

    /// In metres on a plane, for pieces of tens of metres.
    private static func length(of piece: [Point]) -> Double {
        zip(piece, piece.dropFirst()).reduce(0) { metres, step in
            let (a, b) = step
            return metres + GroundMetres.distance(a.lat, a.lon, b.lat, b.lon, GroundMetres.perLonDegree(at: a.lat))
        }
    }
}
