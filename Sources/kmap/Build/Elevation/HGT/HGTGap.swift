/// A line of nodes that no other tile has. It is a gap where it has no height at all: a 0 among
/// heights is a height.
struct HGTGap {
    /// The nodes of this line alone.
    let own: [HGTGapNode]
    /// The end of it, in common with another line.
    let shared: [HGTGapNode]

    var nodes: [HGTGapNode] { own + shared }
}
