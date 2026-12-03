import Foundation

/// Whether 1 input holds ids, asked in ascending order.
struct IDFileCursor {
    private let table: IDTable
    private var at: Int
    private let end: Int

    init(_ table: IDTable, file: Int) {
        self.table = table
        at = file == 0 ? 0 : table.fileEnds[file - 1]
        end = table.fileEnds[file]
    }

    mutating func contains(_ id: Int64) -> Bool {
        table.ids.withUnsafeBufferPointer { ids in
            while at < end, ids[at] < id { at += 1 }
            return at < end && ids[at] == id
        }
    }
}
