import Foundation

/// The relations that miss a member, or hold a relation that does.
struct IncompleteRelations {
    private var ids = Set<Int64>()

    /// Spread from those that miss one to their holders, so a cycle has 1 answer.
    init(among relations: [Int64: RelationRecord]) {
        var holders: [Int64: [Int64]] = [:]
        var queue: [Int64] = []
        for (id, record) in relations {
            var misses = record.hasMissingMember
            for child in record.memberRelations {
                // A lookup by key would copy the record.
                if relations.index(forKey: child) == nil {
                    misses = true
                } else {
                    holders[child, default: []].append(id)
                }
            }
            if misses, ids.insert(id).inserted { queue.append(id) }
        }
        while let id = queue.popLast() {
            for holder in holders[id] ?? [] where ids.insert(holder).inserted { queue.append(holder) }
        }
    }

    func contains(_ id: Int64) -> Bool { ids.contains(id) }
}
