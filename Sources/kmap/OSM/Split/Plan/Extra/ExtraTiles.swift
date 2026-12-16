import Foundation

/// The set of tiles of each node that must reach tiles beyond its own.
struct ExtraTiles {
    private let ids: IDIndex
    private let sets: [Int32]

    init() {
        self.init(ids: IDIndex([]), sets: [])
    }

    init(ids: IDIndex, sets: [Int32]) {
        self.ids = ids
        self.sets = sets
    }

    var isEmpty: Bool { sets.isEmpty }

    func cursor() -> IDCursor { ids.cursor() }

    /// `place` is from a cursor.
    func set(at place: Int) -> Int { Int(sets[place]) }
}
