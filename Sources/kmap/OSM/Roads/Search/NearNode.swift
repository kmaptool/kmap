/// A node of a way in 1 place with a segment of another, or of its own farther on.
struct NearNode {
    /// The number of it in the network, once for each way that has the node.
    let point: Int
    let line: NearestLine
}
