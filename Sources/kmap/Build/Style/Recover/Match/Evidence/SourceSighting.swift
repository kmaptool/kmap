/// 1 way or node as 1 foreign number draws it.
struct SourceSighting {
    /// The levels it was seen at.
    private(set) var levels: ZoomSet
    /// The resolution the extent is of.
    private(set) var finest: Int
    /// Of all its pieces: whole numbers and halves, exact in any order of adding.
    private var pieces: Double
    /// Of the object itself.
    private var whole: Double

    /// - Parameter whole: the extent of the object itself, where it is known.
    init(resolution: Int, extent: Double = 0, whole: Double = .infinity) {
        levels = ZoomSet([resolution])
        finest = resolution
        pieces = extent
        self.whole = whole
    }

    /// The length of a line, the ground of an area, in map units. Tiles overlap, and a border is drawn
    /// for each of its relations: no object is larger than itself.
    var extent: Double { min(pieces, whole) }

    /// Pieces of 1 zoom add up. Of 2 zooms the closer one tells the extent.
    mutating func add(_ other: SourceSighting) {
        levels.formUnion(other.levels)
        if other.finest == finest {
            pieces += other.pieces
            whole = min(whole, other.whole)
        } else if other.finest > finest {
            (finest, pieces, whole) = (other.finest, other.pieces, other.whole)
        }
    }
}
