import Foundation

/// Finds ids in runs, quick where the ids ascend. For 1 thread, so the access is unchecked. No
/// arrays, as they are checked for sharing at every id.
final class IDCursor {
    private let count: Int
    private let windows: UnsafeMutablePointer<IDWindow>
    private let ids: UnsafeMutablePointer<Int64>
    /// The run of the last id found.
    @exclusivity(unchecked) private var last = 0
    /// Owns the memory of the runs.
    private let owner: AnyObject

    init(over runs: [IDRun], of owner: AnyObject) {
        self.owner = owner
        count = runs.count
        windows = .allocate(capacity: max(1, count))
        ids = .allocate(capacity: max(1, count) * PackedIDs.blockSize)
        for (at, run) in runs.enumerated() {
            (windows + at).initialize(to: IDWindow(run, ids: ids + at * PackedIDs.blockSize))
        }
    }

    deinit {
        windows.deallocate()
        ids.deallocate()
    }

    @inline(__always)
    func index(of id: Int64) -> Int? {
        guard count > 0 else { return nil }
        return windows[last].index(of: id) ?? (count > 1 ? indexElsewhere(id) : nil)
    }

    private func indexElsewhere(_ id: Int64) -> Int? {
        for run in 0..<count where run != last {
            guard let found = windows[run].index(of: id) else { continue }
            last = run
            return found
        }
        return nil
    }
}
