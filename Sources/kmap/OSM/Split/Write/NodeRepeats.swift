import Foundation

/// Which nodes an earlier input already wrote.
struct NodeRepeats {
    private let table: IDTable
    private let canMerge: Bool
    private var earlier: [IDFileCursor] = []
    /// Where an input is out of order.
    private var seen: Set<Int64> = []

    init(_ table: IDTable, inputs: Int) {
        self.table = table
        canMerge = table.filesAscend && table.fileEnds.count == inputs
    }

    mutating func start(file: Int) {
        earlier = canMerge ? (0..<file).map { IDFileCursor(table, file: $0) } : []
    }

    mutating func isRepeat(_ id: Int64) -> Bool {
        guard canMerge else { return !seen.insert(id).inserted }
        for i in earlier.indices where earlier[i].contains(id) { return true }
        return false
    }
}
