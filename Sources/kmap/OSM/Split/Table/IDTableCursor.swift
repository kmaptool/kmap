import Foundation

/// Quick where the ids ascend. A class, 1 to a worker, hence the unchecked access.
final class IDTableCursor {
    /// Steps taken before searching instead.
    private static let walk = 64

    private let table: IDTable
    @exclusivity(unchecked) private var at = 0

    init(_ table: IDTable) {
        self.table = table
    }

    func value(for id: Int64) -> UInt16? {
        guard let found = step(to: id) ?? table.index(of: id) else { return nil }
        at = found + 1
        return table.value(at: found)
    }

    private func step(to id: Int64) -> Int? {
        let ids = table.ids
        guard at < ids.count, ids[at] <= id else { return nil }
        var next = at
        let limit = min(ids.count, at + Self.walk)
        while next < limit, ids[next] < id { next += 1 }
        return next < limit && ids[next] == id ? next : nil
    }
}
