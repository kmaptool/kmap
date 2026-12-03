import Foundation

/// Where every way is written.
struct WayTiles {
    /// What `one` holds for a way that is in no 1 tile. No tile has such a number.
    static let spans = UInt16.max, nowhere = UInt16.max - 1

    /// By the number of a set.
    var several: [Int64: Int32] = [:]
    /// The tile of any other.
    let one: IDTable

    /// False for a way with no node in the map.
    func insert(tilesOf way: Int64, into tiles: inout Set<UInt16>, named sets: TileSets) -> Bool {
        if let set = several[way] {
            tiles.formUnion(sets[set])
            return set != TileSets.empty
        }
        guard let tile = one.value(for: way), tile < Self.nowhere else { return false }
        tiles.insert(tile)
        return true
    }
}
