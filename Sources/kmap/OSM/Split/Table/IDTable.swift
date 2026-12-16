import Foundation

/// 16-bit values by id. The ids mostly ascend: a step down or a new file opens a new run. Filled by
/// 1 thread and only read once sealed, so it has no lock.
final class IDTable: @unchecked Sendable {
    /// With more steps down the ids are sorted, which is quicker than merging runs.
    private static let mostSteps = 64

    private let expected: Int
    @exclusivity(unchecked) private var values: [UInt16] = []
    private(set) var files = 0
    /// Strictly, in every input.
    private(set) var filesAscend = true

    /// Kept once sealed, as the owners of the memory of the runs.
    private var filling: [PackedIDs] = []
    /// Instead of `filling`, after too many steps down.
    private var unsorted: [Int64]?
    /// Nil at the start of a file.
    private var lastID: Int64?
    private var fileAscends = true
    /// In all files.
    private var steps = 0

    /// Filled by `seal`. The workers would contend for the reference count of an array.
    @exclusivity(unchecked) private var runs = GrowingMemory<IDRun>()
    /// The run of each file where `filesAscend`, or -1 for an empty file.
    private var runOfFile: [Int] = []

    init(expecting count: Int) {
        expected = count
        values.reserveCapacity(count)
    }

    var count: Int { values.count }

    /// A repeated id has its first value with several files, its last with 1 file.
    private var keepsFirst: Bool { files > 1 }

    // MARK: Filling

    func append(_ id: Int64, _ value: UInt16) {
        follow(with: id)
        lastID = id
        values.append(value)
        if unsorted == nil { filling[filling.count - 1].append(id) } else { unsorted?.append(id) }
    }

    func append(ids: [Int64], values newValues: [UInt16]) {
        guard let first = ids.first else { return }
        guard unsorted == nil, Self.ascend(ids) else {
            for (id, value) in zip(ids, newValues) { append(id, value) }
            return
        }
        follow(with: first)
        guard unsorted == nil else { return append(ids: ids, values: newValues) }
        lastID = ids.last
        values.append(contentsOf: newValues)
        ids.withUnsafeBufferPointer { filling[filling.count - 1].append($0) }
    }

    func replaceValue(at index: Int, with value: UInt16) {
        values[index] = value
    }

    /// Whether the ids of the file ascend strictly.
    @discardableResult
    func endFile() -> Bool {
        let ascends = fileAscends
        if !ascends { filesAscend = false }
        files += 1
        runOfFile.append(lastID == nil ? -1 : filling.count - 1)
        lastID = nil
        fileAscends = true
        return ascends
    }

    /// Ends the filling and gives the copies of an id 1 value. Returns the ids whose copies had
    /// different values.
    @discardableResult
    func seal() -> [Int64] {
        var disagreeing: [Int64] = []
        if var ids = unsorted {
            unsorted = nil
            disagreeing = IDValueSort.sort(&ids, &values, keepingFirst: keepsFirst)
            filling = [PackedIDs(expecting: ids.count)]
            ids.withUnsafeBufferPointer { filling[0].append($0) }
        }
        var start = 0
        for ids in filling {
            let run = IDRun(start: start, ids: ids.close())
            runs.append(run)
            start += run.count
        }
        for later in 0..<runs.count {
            for earlier in 0..<later { agree(runs.start[earlier], runs.start[later], noting: &disagreeing) }
        }
        return disagreeing
    }

    // MARK: Searching

    func value(for id: Int64) -> UInt16? {
        index(of: id).map { values[$0] }
    }

    /// The workers would contend for the reference count of `values` itself.
    func value(at index: Int) -> UInt16 { values[index] }

    func index(of id: Int64) -> Int? {
        for run in 0..<runs.count {
            if let found = runs.start[run].index(of: id) { return found }
        }
        return nil
    }

    /// -1 for a missing id. Quicker than one by one, as the cache misses overlap.
    func indices(of wanted: UnsafeBufferPointer<Int64>, into out: UnsafeMutablePointer<Int64>) {
        guard runs.count > 0 else { return out.update(repeating: -1, count: wanted.count) }
        runs.start[0].indices(of: wanted, into: out)
        var missing = runs.count > 1 ? wanted.indices.filter { out[$0] < 0 } : []
        for run in 1..<max(1, runs.count) where !missing.isEmpty {
            let asked = missing.map { wanted[$0] }
            let found = [Int64](unsafeUninitializedCapacity: asked.count) { buffer, count in
                asked.withUnsafeBufferPointer { runs.start[run].indices(of: $0, into: buffer.baseAddress!) }
                count = asked.count
            }
            for (at, place) in zip(missing, found) { out[at] = place }
            missing = zip(missing, found).filter { $1 < 0 }.map(\.0)
        }
    }

    /// Over the whole table.
    func cursor() -> IDCursor { IDCursor(over: (0..<runs.count).map { runs.start[$0] }, of: self) }

    /// Over the files before `file`. Only where `filesAscend`.
    func cursor(before file: Int) -> IDCursor {
        IDCursor(over: runOfFile[..<file].filter { $0 >= 0 }.map { runs.start[$0] }, of: self)
    }

    // MARK: Runs

    /// Opens a run at the first id of a file and at a step down.
    private func follow(with id: Int64) {
        if let lastID {
            if id > lastID { return }
            fileAscends = false
            steps += 1
            if steps > Self.mostSteps, unsorted == nil { loosen() }
        }
        if unsorted == nil { filling.append(PackedIDs(expecting: lastID == nil ? expected - count : 0)) }
    }

    /// Unpacks the ids, to be sorted.
    private func loosen() {
        var ids: [Int64] = []
        ids.reserveCapacity(max(expected, count))
        for run in filling {
            let run = IDRun(start: 0, ids: run.close())
            var block = [Int64](repeating: 0, count: PackedIDs.blockSize)
            for at in 0..<run.blocks {
                let held = run.unpack(at, into: &block)
                ids.append(contentsOf: block[..<held])
            }
        }
        filling = []
        unsorted = ids
    }

    /// Gives the copies of an id in 2 runs 1 value.
    private func agree(_ earlier: IDRun, _ later: IDRun, noting disagreeing: inout [Int64]) {
        let differing = values.withUnsafeBufferPointer { values in
            // Only read by the workers.
            nonisolated(unsafe) let values = values
            return IDOverlap.of(earlier, later) { values[$0] != values[$1] }
        }
        for (id, first, second) in differing {
            disagreeing.append(id)
            if keepsFirst { values[second] = values[first] } else { values[first] = values[second] }
        }
    }

    private static func ascend(_ ids: [Int64]) -> Bool {
        ids.withUnsafeBufferPointer { ids in
            var at = 1
            while at < ids.count, ids[at] > ids[at - 1] { at += 1 }
            return at >= ids.count
        }
    }
}
