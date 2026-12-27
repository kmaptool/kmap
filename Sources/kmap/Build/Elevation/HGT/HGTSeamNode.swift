/// A node of the east or the south edge of a tile, in common with other tiles.
struct HGTSeamNode {
    let node: Int
    /// The last node before it that the samples of the tile itself reach.
    let inner: Int
    /// The height it should have. Nil where no other tile has the node.
    let sample: UInt16?
}
