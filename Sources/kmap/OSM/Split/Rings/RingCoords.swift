import CVector
import Foundation

/// The places of the ring nodes, filled by all the readers at once. A slot is written atomically,
/// so there is no lock.
final class RingCoords: @unchecked Sendable {
    private let ids: IDIndex
    private let slots: UnsafeMutablePointer<UInt64>
    private let conflict = Locked(false)

    init(ids: [Int64]) {
        self.ids = IDIndex(ids)
        slots = .allocate(capacity: max(1, ids.count))
        slots.initialize(repeating: 0, count: max(1, ids.count))
    }

    deinit { slots.deallocate() }

    subscript(id: Int64) -> MapPoint? {
        ids.index(of: id).flatMap { RingPlace(word: slots[$0]) }?.point
    }

    /// The first point stands.
    func put(_ point: MapPoint, at rank: Int, file: Int) {
        let word = RingPlace(point: point, file: file).word
        let held = kmap_claim_slot(slots + rank, word)
        guard held != word, let place = RingPlace(word: held), place.file == file else { return }
        conflict.withLock { $0 = true }
    }

    /// Whether a file had a node at 2 places since the last call.
    func takeConflict() -> Bool {
        conflict.withLock { held in
            defer { held = false }
            return held
        }
    }

    func forget(file: Int) {
        for rank in 0..<ids.count where RingPlace(word: slots[rank])?.file == file { slots[rank] = 0 }
    }

    /// For 1 reader, in file order. The first copy stands, or the last one with `lastStands`.
    func settle(_ point: MapPoint, at rank: Int, file: Int, lastStands: Bool) {
        guard lastStands || slots[rank] == 0 else { return }
        slots[rank] = RingPlace(point: point, file: file).word
    }
}
