/// The number of a map for a device: of 2 maps with 1 id it shows 1.
enum FamilyID {
    /// The first one given, clear of the product ids of Garmin.
    static let first = 6300
    /// A tile id is the family id and 4 digits, and mkgmap takes 8 digits exactly.
    static let range = 1000...9999
    /// The default of mkgmap, which a map of another tool may have.
    static let reserved: Set<Int> = [6324]

    /// The first free one, from `first` to the end of the range and then from its start.
    static func next(after taken: [Int]) -> Int {
        let taken = reserved.union(taken)
        let order = Array(first...range.upperBound) + Array(range.lowerBound..<first)
        return order.first { !taken.contains($0) } ?? range.lowerBound
    }
}
