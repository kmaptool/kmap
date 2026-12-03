import CVector
import Foundation

/// Where the ring nodes are, filled by every reader at once. `@unchecked Sendable`: a slot is
/// written atomically.
final class RingCoords: @unchecked Sendable {
    private static let fenceStride = 64

    private let ids: [Int64]
    private let fences: IDFences
    private let slots: UnsafeMutablePointer<UInt64>
    private let conflict = Locked(false)

    init(ids: [Int64]) {
        self.ids = ids
        fences = IDFences(over: ids, stride: Self.fenceStride)
        slots = .allocate(capacity: max(1, ids.count))
        slots.initialize(repeating: 0, count: max(1, ids.count))
    }

    deinit { slots.deallocate() }

    subscript(id: Int64) -> MapPoint? {
        rank(of: id).flatMap { RingPlace(word: slots[$0]) }?.point
    }

    /// The first to arrive stands.
    func put(_ point: MapPoint, at rank: Int, file: Int) {
        let word = RingPlace(point: point, file: file).word
        let held = kmap_claim_slot(slots + rank, word)
        guard held != word, let place = RingPlace(word: held), place.file == file else { return }
        conflict.withLock { $0 = true }
    }

    /// Whether a file held a node at 2 places since last asked.
    func takeConflict() -> Bool {
        conflict.withLock { held in
            defer { held = false }
            return held
        }
    }

    func forget(file: Int) {
        for rank in ids.indices where RingPlace(word: slots[rank])?.file == file { slots[rank] = 0 }
    }

    /// For 1 reader in order: the first copy stands, or the file's last.
    func settle(_ point: MapPoint, at rank: Int, file: Int, lastStands: Bool) {
        guard lastStands || slots[rank] == 0 else { return }
        slots[rank] = RingPlace(point: point, file: file).word
    }

    private func rank(of id: Int64) -> Int? {
        ids.withUnsafeBufferPointer { ids in
            fences.window(of: id, among: ids.count).flatMap { IDSearch.index(of: id, in: ids, within: $0) }
        }
    }
}
