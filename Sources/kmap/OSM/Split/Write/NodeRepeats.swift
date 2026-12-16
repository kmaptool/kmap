import Foundation

/// Finds the nodes that an earlier input has too. For 1 thread.
struct NodeRepeats {
    private let earlier: IDCursor

    /// Nil for several inputs with one whose ids do not ascend: an id may repeat within it.
    init?(_ table: IDTable, file: Int) {
        guard table.filesAscend || table.files == 1 else { return nil }
        earlier = table.cursor(before: file)
    }

    func isRepeat(_ id: Int64) -> Bool { earlier.index(of: id) != nil }
}
