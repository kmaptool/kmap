/// The objects of the ground with 1 meaning that 1 rule of ours draws, or none.
struct GroundKind: Hashable {
    let tag: String
    let given: RuledNumbers
    /// The rule that ends the reading, by its place in `ObjectNumbers`.
    var rule: Int?
    /// Those that draw it too and go on.
    var passed: [Int] = []
    /// Of a road, whether it is mapped as an area: a square is drawn otherwise than a street.
    var isSquare = false

    static func isSquare(_ tags: [String: String]) -> Bool { tags["area"] == "yes" }
}
