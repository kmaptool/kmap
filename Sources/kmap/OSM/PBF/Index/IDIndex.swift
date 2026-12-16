import Foundation

/// The places of ascending ids.
struct IDIndex {
    private let run: IDRun
    /// Owns the memory of the run.
    private let packed: PackedIDs

    /// Nothing may be appended to `packed` after.
    init(_ packed: PackedIDs) {
        self.packed = packed
        run = IDRun(start: 0, ids: packed.close())
    }

    init(_ ids: [Int64]) {
        let packed = PackedIDs(expecting: ids.count)
        ids.withUnsafeBufferPointer { packed.append($0) }
        self.init(packed)
    }

    var count: Int { run.count }

    func index(of id: Int64) -> Int? { run.index(of: id) }

    /// -1 for a missing id.
    func indices(of wanted: UnsafeBufferPointer<Int64>, into out: UnsafeMutablePointer<Int64>) {
        run.indices(of: wanted, into: out)
    }

    func cursor() -> IDCursor { IDCursor(over: [run], of: packed) }
}
