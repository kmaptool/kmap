import Foundation

/// The edges of areas along 1 axis, by the grid cell they fall in.
struct GridEdges {
    /// The last start and the first end in each cell that has one.
    private var lastLow: [Int32: Int32] = [:]
    private var firstHigh: [Int32: Int32] = [:]

    init(lows: [Int32], highs: [Int32]) {
        for low in lows { lastLow.merge([Self.line(below: low): low], uniquingKeysWith: max) }
        // An end on a line is in no area's way.
        for high in highs where high != Self.line(below: high) {
            firstHigh.merge([Self.line(below: high): high], uniquingKeysWith: min)
        }
    }

    func snapped(low: Int32) -> Int32 {
        let below = Self.line(below: low)
        if let high = firstHigh[below], high <= low { return Self.nearestLine(to: low) }
        return below
    }

    func snapped(high: Int32) -> Int32 {
        let below = Self.line(below: high)
        if high == below { return high }
        if let low = lastLow[below], low >= high { return Self.nearestLine(to: high) }
        return below + MapUnits.grain
    }

    private static func line(below edge: Int32) -> Int32 { edge & ~MapUnits.gridMask }

    private static func nearestLine(to edge: Int32) -> Int32 { line(below: edge + MapUnits.grain / 2) }
}
