/// A column of the tile index: an entry a tile.
struct GEDTM30Column: Sendable {
    let offset: Int64
    let entrySize: Int
    let count: Int
}
