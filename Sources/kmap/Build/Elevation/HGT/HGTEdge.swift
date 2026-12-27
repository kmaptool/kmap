/// An edge of a .hgt tile.
enum HGTEdge: String, CaseIterable {
    case east
    case west
    case south
    case north

    /// The number of a node of the line that is `inwards` lines from the edge. The nodes are
    /// counted by rows from the north-west corner.
    func node(_ i: Int, _ grid: HGTGrid, inwards: Int) -> Int {
        let side = grid.side, last = side - 1
        return switch self {
        case .east: i * side + last - inwards
        case .west: i * side + inwards
        case .south: (last - inwards) * side + i
        case .north: inwards * side + i
        }
    }
}
