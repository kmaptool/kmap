/// The vertices of a line or a ring that simplifying keeps to the last: 2 far ends and the vertex
/// farthest from the line between them.
struct KeyVertices {
    let cells: [UInt64]

    init(_ chain: [UInt64]) {
        guard var first = chain.first, var last = chain.last else {
            cells = []
            return
        }
        if first == last, chain.count > 1 {
            let start = first
            first = Self.farthest(in: chain) { GarminGrid.distance(start, $0) }
            last = Self.farthest(in: chain) { [first] in GarminGrid.distance(first, $0) }
        }
        let bend = Self.farthest(in: chain) { [first, last] in GarminGrid.spread(of: $0, from: first, to: last) }
        cells = [first, last, bend].reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private static func farthest(in chain: [UInt64], _ distance: (UInt64) -> Double) -> UInt64 {
        var far = chain[0], most = 0.0
        for cell in chain {
            let distance = distance(cell)
            if distance > most { (far, most) = (cell, distance) }
        }
        return far
    }
}
