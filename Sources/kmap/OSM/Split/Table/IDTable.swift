import CVector
import Foundation

/// A 16-bit value for each of many ids, which mostly ascend: a step down opens a new run.
/// Filled by 1 thread and only read once shared, hence all that is unchecked.
final class IDTable: @unchecked Sendable {
    private static let fenceStride = 4096
    /// Merging more takes longer than sorting them.
    private static let mostRunsMerged = 64

    @exclusivity(unchecked) private(set) var ids: [Int64] = []
    @exclusivity(unchecked) private var values: [UInt16] = []
    private(set) var fileEnds: [Int] = []
    /// Strictly, in every input.
    private(set) var filesAscend = true

    @exclusivity(unchecked) private var runs: [Int] = [0]
    @exclusivity(unchecked) private var fences = IDFences.none
    private var lastID = Int64.min

    init(expecting count: Int) {
        ids.reserveCapacity(count)
        values.reserveCapacity(count)
    }

    var count: Int { ids.count }

    /// Several files keep a repeated id's first value, 1 file its last.
    private var keepsFirst: Bool { fileEnds.count > 1 }

    // MARK: Filling

    func append(_ id: Int64, _ value: UInt16) {
        if id <= lastID { runs.append(ids.count) }
        lastID = id
        ids.append(id)
        values.append(value)
    }

    func append(ids newIDs: [Int64], values newValues: [UInt16]) {
        guard let first = newIDs.first, let last = newIDs.last else { return }
        guard first > lastID, Self.ascends(newIDs, from: 0) else {
            for (id, value) in zip(newIDs, newValues) { append(id, value) }
            return
        }
        lastID = last
        ids.append(contentsOf: newIDs)
        values.append(contentsOf: newValues)
    }

    func replaceValue(at index: Int, with value: UInt16) {
        values[index] = value
    }

    /// Whether the ids of the file ascend strictly.
    @discardableResult
    func endFile() -> Bool {
        let ascends = Self.ascends(ids, from: fileEnds.last ?? 0)
        if !ascends { filesAscend = false }
        fileEnds.append(ids.count)
        return ascends
    }

    /// Makes searches quick and the copies of an id agree. Nothing may be appended after.
    ///
    /// Returns the ids whose copies had different values.
    @discardableResult
    func seal() -> [Int64] {
        let disagreeing = runs.count > 1 ? settleRepeats() : []
        fences = runs.count == 1 && ids.count > Self.fenceStride ? IDFences(over: ids, stride: Self.fenceStride) : .none
        return disagreeing
    }

    // MARK: Searching

    func value(for id: Int64) -> UInt16? {
        index(of: id).map { values[$0] }
    }

    /// Handing `values` out would have the workers contend for its count.
    func value(at index: Int) -> UInt16 { values[index] }

    func index(of id: Int64) -> Int? {
        ids.withUnsafeBufferPointer { ids in
            if !fences.isEmpty {
                guard let window = fences.window(of: id, among: ids.count) else { return nil }
                return IDSearch.index(of: id, in: ids, within: window)
            }
            for run in runs.indices.reversed() {
                if let found = IDSearch.index(of: id, in: ids, within: range(ofRun: run)) { return found }
            }
            return nil
        }
    }

    /// -1 for an id not held. Searched side by side so the waits on memory overlap. False where
    /// the table has no fences.
    func indices(of wanted: UnsafeBufferPointer<Int64>, into out: UnsafeMutablePointer<Int64>) -> Bool {
        guard !fences.isEmpty, let first = wanted.baseAddress else { return false }
        ids.withUnsafeBufferPointer { ids in
            fences.ids.withUnsafeBufferPointer { fenceIDs in
                kmap_find_fenced(
                    ids.baseAddress,
                    ids.count,
                    fenceIDs.baseAddress,
                    fenceIDs.count,
                    fences.stride,
                    first,
                    wanted.count,
                    out
                )
            }
        }
        return true
    }

    // MARK: Repeated ids

    /// Gives every copy of an id 1 value.
    private func settleRepeats() -> [Int64] {
        guard filesAscend || runs.count <= Self.mostRunsMerged else {
            runs = [0]
            return IDValueSort.sort(&ids, &values, keepingFirst: keepsFirst)
        }
        var disagreeing: [Int64] = []
        for later in runs.indices.dropFirst() {
            for earlier in 0..<later { agree(range(ofRun: earlier), range(ofRun: later), noting: &disagreeing) }
        }
        return disagreeing
    }

    private func agree(_ earlier: Range<Int>, _ later: Range<Int>, noting disagreeing: inout [Int64]) {
        let keepsFirst = keepsFirst
        ids.withUnsafeBufferPointer { ids in
            var e = earlier.lowerBound, l = later.lowerBound
            while e < earlier.upperBound, l < later.upperBound {
                if ids[e] < ids[l] {
                    e += 1
                } else if ids[e] > ids[l] {
                    l += 1
                } else {
                    if values[l] != values[e] {
                        disagreeing.append(ids[l])
                        if keepsFirst { values[l] = values[e] } else { values[e] = values[l] }
                    }
                    e += 1
                    l += 1
                }
            }
        }
    }

    private func range(ofRun run: Int) -> Range<Int> {
        runs[run]..<(run + 1 < runs.count ? runs[run + 1] : ids.count)
    }

    private static func ascends(_ ids: [Int64], from start: Int) -> Bool {
        ids.withUnsafeBufferPointer { ids in
            var at = start + 1
            while at < ids.count, ids[at] > ids[at - 1] { at += 1 }
            return at >= ids.count
        }
    }
}
