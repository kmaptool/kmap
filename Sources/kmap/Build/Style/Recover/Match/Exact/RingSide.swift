/// On which side of a closed way a ring along it lies: what is drawn from the way fills it, a wood cut
/// around a glade is outside.
enum RingSide {
    /// Also where it is not known.
    static func isInner<Chain: RandomAccessCollection>(_ ring: Chain, of way: [UInt64], _ turn: ChainTurn) -> Bool
    where Chain.Element == UInt64, Chain.Index == Int {
        let sides = GarminGrid.signedArea(of: ring) * GarminGrid.signedArea(of: way)
        switch turn {
        case .same: return sides >= 0
        case .opposite: return sides <= 0
        case .either: return true
        }
    }

    /// By the places of the ring's corners on the way: the drawing of a far zoom leaves corners out.
    static func turn(of corners: [UInt64], along way: [UInt64]) -> ChainTurn {
        var places: [UInt64: Int] = [:]
        for (at, cell) in way.enumerated() where places[cell] == nil { places[cell] = at }
        let met = corners.compactMap { places[$0] }
        var onward = 0
        for (from, to) in zip(met, met.dropFirst()) {
            // The shorter way round.
            let step = (to - from + way.count) % way.count
            onward += step * 2 < way.count ? 1 : -1
        }
        return onward == 0 ? .either : onward > 0 ? .same : .opposite
    }
}
