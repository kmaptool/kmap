import Foundation

enum RoadWidths {
    /// A motorway drawn at every zoom takes a width the overview carries, and the driveway beside
    /// it must not come out wider.
    static func ordered(
        _ ported: [PortedCode],
        ranks: [Int: Int],
        theirs: TypSource?
    ) -> [PortedCode] {
        guard let theirs, !ranks.isEmpty else { return ported }
        var narrowest = Int.max
        var capped: [Int: Int] = [:]
        let roads = ported.filter { $0.kind == .line && ranks[$0.ours] != nil }
        // A whole rank at a time: the classes of 1 rank are 1 road to a driver and share 1 width.
        for rank in Set(roads.compactMap { ranks[$0.ours] }).sorted(by: >) {
            let here = roads.filter { ranks[$0.ours] == rank }
            let widths = here.compactMap {
                $0.width ?? theirs.section(.line, $0.theirs)?.lineWidth
            }
            guard let width = widths.min() else { continue }
            narrowest = min(narrowest, width)
            for port in here { capped[port.ours] = narrowest }
        }
        return ported.map { port in
            guard let width = capped[port.ours], port.kind == .line, width != port.width
            else { return port }
            // A copy, not a rebuild: the rivals and weight that settled the number stay.
            var capped = port
            capped.width = width
            return capped
        }
    }
}
