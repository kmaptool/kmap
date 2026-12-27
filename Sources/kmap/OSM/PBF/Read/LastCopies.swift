/// The copies that count where a file has an object several times: a map takes the last one.
enum LastCopies {
    /// The indices of the last copy of each id, in order.
    static func indices<ID: Comparable & Hashable>(of ids: some RandomAccessCollection<ID>) -> [Int] {
        // The ids of a sorted file rise.
        guard zip(ids, ids.dropFirst()).contains(where: { $0 >= $1 }) else { return Array(0..<ids.count) }
        var seen = Set<ID>()
        return ids.enumerated().reversed().filter { seen.insert($0.element).inserted }.map(\.offset).reversed()
    }
}
