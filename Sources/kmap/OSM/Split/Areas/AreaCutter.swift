import Foundation

struct AreaCutter {
    private static let mostAreas = 4096

    let density: DensityTable
    let cap: Int

    /// Ground in no area draws blank, so only a half without a node is left out.
    func areas() throws -> [TileArea] {
        var out: [TileArea] = []
        var queue = ground().map { (rect: $0, tiles: tilesNeeded(for: density.count($0))) }
        while let (rect, tiles) = queue.popLast() {
            let nodes = density.count(rect)
            if nodes == 0 { continue }
            guard let halves = try halves(of: rect, nodes: nodes, tiles: tiles, made: out.count + queue.count) else {
                out.append(rect.area)
                continue
            }
            let lower = density.count(halves.lower)
            queue.append((halves.lower, tilesNeeded(for: lower)))
            queue.append((halves.upper, tilesNeeded(for: nodes - lower)))
        }
        return out
    }

    /// The box round the nodes, or across 180 deg its 2 sides.
    func ground() -> [GridRect] {
        let box = density.occupied
        let seam = MapUnits.halfCircle >> MapUnits.gridShift
        let gap = density.widestGap(in: box, along: .lon)
        let roundTheBack = Int(seam - box.maxLon) + Int(box.minLon + seam)
        guard gap.count > roundTheBack else { return [box] }
        var west = box.narrowed(to: box.minLon..<gap.lowerBound, along: .lon)
        var east = box.narrowed(to: gap.upperBound..<box.maxLon, along: .lon)
        if roundTheBack < GroundPart.gapCells {
            west.minLon = -seam
            east.maxLon = seam
        }
        return [west, east]
    }

    func splitAcrossGap(_ rect: GridRect) -> (lower: GridRect, upper: GridRect)? {
        for axis in GridAxis.allCases {
            let span = rect.span(along: axis)
            let gap = density.widestGap(in: rect, along: axis)
            // A gap that runs off either end is margin.
            guard gap.count >= GroundPart.gapCells, gap.lowerBound > span.lowerBound, gap.upperBound < span.upperBound
            else { continue }
            return rect.cut(at: gap.lowerBound + Int32(gap.count / 2), along: axis)
        }
        return nil
    }

    /// The lower half takes `share` of the nodes; nil for 1 cell.
    func split(_ rect: GridRect, share: Double) -> (lower: GridRect, upper: GridRect)? {
        let axis = rect.longerAxis
        let span = rect.span(along: axis)
        guard span.count > 1 else { return nil }
        let wanted = Int(Double(density.count(rect)) * share)
        var held = 0
        var cut = span.lowerBound + 1
        for line in span {
            held += density.count(line: line, across: axis, in: rect)
            if held >= wanted {
                cut = line + 1
                break
            }
        }
        return rect.cut(at: max(span.lowerBound + 1, min(span.upperBound - 1, cut)), along: axis)
    }

    private func tilesNeeded(for nodes: Int) -> Int { (nodes - 1) / cap + 1 }

    private func halves(
        of rect: GridRect,
        nodes: Int,
        tiles: Int,
        made: Int
    ) throws -> (lower: GridRect, upper: GridRect)? {
        // First, or 1 tile over far islands would claim all the sea between them.
        if let parted = splitAcrossGap(rect) { return parted }
        guard tiles > 1, nodes > cap else { return nil }
        guard made < Self.mostAreas else { throw SplitTrouble.tooManyAreas(made, most: Self.mostAreas) }
        return split(rect, share: Double(tiles / 2) / Double(tiles))
    }
}
