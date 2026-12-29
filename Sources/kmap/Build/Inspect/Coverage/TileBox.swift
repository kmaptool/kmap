struct TileBox {
    let name: String
    /// The east edge of a tile over 180 deg is past 180.
    let box: BBox
}
