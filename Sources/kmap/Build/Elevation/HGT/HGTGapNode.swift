/// A node past the last samples of a tile, where no other tile has it.
struct HGTGapNode {
    let node: Int
    /// The nodes with heights on both sides of it, the same one at an edge.
    let far: Int
    let near: Int
    /// `line` of `lines` steps from the far one to the near one.
    let line: Int
    let lines: Int

    /// In line with both, or 0 where one has no height.
    func sample(far: UInt16, near: UInt16) -> UInt16 {
        far == 0 || near == 0 ? 0 : HGTTile.slope(from: far, to: near, line: line, of: lines)
    }
}
