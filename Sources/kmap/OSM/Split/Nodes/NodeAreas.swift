import Foundation

struct NodeAreas {
    /// An `AreaNames` value for each node.
    let table: IDTable
    let names: AreaNames

    init(expecting count: Int) {
        table = IDTable(expecting: count)
        names = AreaNames()
    }

    /// Nil for a node no input holds.
    func areas(ofNode id: Int64) -> [UInt16]? {
        table.value(for: id).map(names.areas)
    }
}
