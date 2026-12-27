import Foundation

/// Where every way is written.
struct WayTiles {
    /// What `one` holds for a way that is in no 1 tile, or `AreaNames.outside` for one beyond the map. No
    /// tile has such a number.
    static let spans = UInt16.max
    /// Beside the number of a tile, which is lower.
    private static let nearFlag: UInt16 = 0x4000

    /// By the number of a set.
    var several: [Int64: Int32] = [:]
    /// The tile of any other.
    let one: IDTable

    /// What `one` holds for a way in 1 tile and near another.
    static func near(_ tile: UInt16) -> UInt16 { tile | nearFlag }

    func place(of way: Int64) -> WayPlace {
        if let set = several[way] { return .set(set) }
        guard let tile = one.value(for: way) else { return .absent }
        if let sides = AreaNames.sides(of: tile) { return .beyond(sides) }
        return tile & Self.nearFlag == 0 ? .tile(tile) : .near(tile & ~Self.nearFlag)
    }
}
