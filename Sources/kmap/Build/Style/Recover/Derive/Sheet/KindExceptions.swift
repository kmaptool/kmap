/// The kinds of objects that a rule is not for, by how their map draws them.
enum KindExceptions {
    /// The kinds with most objects drawn otherwise, and `shop=*` where no kind of shops is drawn by the rule.
    /// The kinds with few objects are judged together.
    /// - Parameters:
    ///   - drawn: the objects that the rule is for, by kind.
    ///   - otherwise: the others. Those among `drawn` too do not count.
    static func kinds(drawn: [String: Set<Int64>], otherwise: [String: Set<Int64>]) -> [String] {
        let families = Dictionary(grouping: Set(drawn.keys).union(otherwise.keys), by: DeriveKeys.key(of:))
        return families.sorted { $0.key < $1.key }.flatMap { key, tags in
            var without: [String] = [], rare = (kinds: 0, drawn: 0, bare: 0)
            for tag in tags.sorted() {
                let own = drawn[tag] ?? [], bare = (otherwise[tag] ?? []).subtracting(own).count
                if own.count + bare < DeriveThresholds.fewestWitnesses {
                    rare = (rare.kinds + 1, rare.drawn + own.count, rare.bare + bare)
                } else if bare >= DeriveThresholds.fewestWitnesses, bare > own.count {
                    without.append(tag)
                }
            }
            let isWhole =
                without.count >= DeriveThresholds.fewestFamily && without.count + rare.kinds == tags.count
                && rare.drawn <= rare.bare
            return isWhole ? ["\(key)=*"] : without
        }
    }
}
