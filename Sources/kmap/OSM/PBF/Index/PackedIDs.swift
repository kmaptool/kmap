import CVector
import Foundation

/// Ascending ids, mostly in 1 or 2 bytes each. Filled by 1 thread and only read once closed, so it
/// has no lock.
final class PackedIDs: @unchecked Sendable {
    static let blockSize = Int(KMAP_BLOCK_IDS)
    private static let largestBlock = Int(KMAP_LARGEST_BLOCK)

    private var firsts: GrowingMemory<Int64>
    private var fences = GrowingMemory<Int64>()
    private var spots: GrowingMemory<UInt32>
    private var bytes = GrowingMemory<UInt8>()
    /// The ids of the block not full yet.
    private var open: [Int64] = []
    private var packed = 0

    init(expecting count: Int) {
        let blocks = count / Self.blockSize + 1
        firsts = GrowingMemory(capacity: blocks)
        spots = GrowingMemory(capacity: blocks)
        open.reserveCapacity(Self.blockSize)
    }

    var count: Int { packed + open.count }

    /// The ids are to ascend.
    func append(_ id: Int64) {
        open.append(id)
        if open.count == Self.blockSize { packOpen() }
    }

    func append(_ ids: UnsafeBufferPointer<Int64>) {
        var at = 0
        while at < ids.count, !open.isEmpty {
            append(ids[at])
            at += 1
        }
        while ids.count - at >= Self.blockSize {
            pack(ids.baseAddress! + at)
            packed += Self.blockSize
            at += Self.blockSize
        }
        while at < ids.count {
            append(ids[at])
            at += 1
        }
    }

    /// Valid only as long as this object. Nothing may be appended after.
    func close() -> kmap_packed_ids {
        let count = count
        if let last = open.last {
            while !open.isEmpty { append(last) }
        }
        for block in stride(from: 0, to: firsts.count, by: Self.blockSize) { fences.append(firsts.start[block]) }
        firsts.trim()
        spots.trim()
        bytes.trim()
        return kmap_packed_ids(
            firsts: firsts.start,
            fences: fences.start,
            spots: spots.start,
            bytes: bytes.start,
            count: count,
            blocks: firsts.count,
            count_fences: fences.count
        )
    }

    private func packOpen() {
        open.withUnsafeBufferPointer { pack($0.baseAddress!) }
        packed += open.count
        open.removeAll(keepingCapacity: true)
    }

    private func pack(_ ids: UnsafePointer<Int64>) {
        let spot = UInt32(bytes.count / Self.blockSize)
        var width: Int32 = 0
        bytes.take(atMost: Self.largestBlock) { out in
            width = kmap_pack_ids(ids, out)
            return Self.blockSize << Int(width)
        }
        firsts.append(ids[0])
        spots.append(spot << 2 | UInt32(width))
    }
}
