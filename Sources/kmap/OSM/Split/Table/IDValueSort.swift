import Foundation

/// Sorts ids and their values together, in place beside 1 index an entry.
enum IDValueSort {
    /// Returns the ids whose copies had different values.
    static func sort(_ ids: inout [Int64], _ values: inout [UInt16], keepingFirst: Bool) -> [Int64] {
        if ids.count <= Int(UInt32.max) {
            var order: [UInt32] = order(of: ids)
            permute(&ids, &values, by: &order)
        } else {
            var order: [Int] = order(of: ids)
            permute(&ids, &values, by: &order)
        }
        return dropRepeats(&ids, &values, keepingFirst: keepingFirst)
    }

    /// Copies of an id stay in order of arrival.
    private static func order<Index: BinaryInteger>(of ids: [Int64]) -> [Index] {
        var order = [Index](unsafeUninitializedCapacity: ids.count) { buffer, filled in
            for i in 0..<ids.count { buffer[i] = Index(i) }
            filled = ids.count
        }
        ids.withUnsafeBufferPointer { ids in
            order.sort { a, b in
                let first = ids[Int(a)], second = ids[Int(b)]
                return first != second ? first < second : a < b
            }
        }
        return order
    }

    /// Cycle by cycle; a place already filled names itself in `order`.
    private static func permute<Index: BinaryInteger>(
        _ ids: inout [Int64],
        _ values: inout [UInt16],
        by order: inout [Index]
    ) {
        for first in order.indices where Int(order[first]) != first {
            let id = ids[first], value = values[first]
            var at = first
            while true {
                let from = Int(order[at])
                order[at] = Index(at)
                if from == first { break }
                ids[at] = ids[from]
                values[at] = values[from]
                at = from
            }
            ids[at] = id
            values[at] = value
        }
    }

    private static func dropRepeats(_ ids: inout [Int64], _ values: inout [UInt16], keepingFirst: Bool) -> [Int64] {
        var kept = 0
        var disagreeing: [Int64] = []
        for at in ids.indices {
            if kept > 0, ids[kept - 1] == ids[at] {
                if values[kept - 1] != values[at] { disagreeing.append(ids[at]) }
                if !keepingFirst { values[kept - 1] = values[at] }
            } else {
                ids[kept] = ids[at]
                values[kept] = values[at]
                kept += 1
            }
        }
        ids.removeLast(ids.count - kept)
        values.removeLast(values.count - kept)
        return disagreeing
    }
}
