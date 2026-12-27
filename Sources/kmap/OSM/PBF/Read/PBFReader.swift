import Foundation

struct PBFReader {
    let url: URL
    /// True ends the pass. The cancellation of a task is not seen on other threads.
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent

    /// Nil for a box with its sides swapped too, as 176 to -178 over 180 deg.
    func headerBBox() throws -> BBox? {
        let box = try mapped { file in try PBFBlobs.header(in: file).flatMap(PBFHeader.box) }
        return box.flatMap { $0.isValid ? $0 : nil }
    }

    func opensAsAnExtract() -> Bool {
        (try? mapped { PBFBlobs.header(in: $0) != nil }) ?? false
    }

    func nodeBounds() throws -> BBox? {
        var bounds = NodeBounds()
        try read(into: &bounds)
        return bounds.box.isValid ? bounds.box : nil
    }

    /// In file order, on this thread.
    func read<Sink: OSMSink>(into sink: inout Sink) throws {
        let width = Machine.readers
        var batch = InflatedBatch(width: width)
        var buffers = DecodeBuffers()
        try mapped { file in
            let all = try dataBlobs(in: file)
            let (numbers, notes) = try select(all, in: file, wanted: sink.wantedParts)
            let blobs = numbers.map { all[$0] }
            for first in stride(from: 0, to: blobs.count, by: width) {
                let range = first..<min(first + width, blobs.count)
                try checkStop()
                try batch.inflate(blobs[range])
                for i in range {
                    try notes.note(i, holds: batch.decode(i - first, into: &sink, buffers: &buffers))
                }
                progress(Double(range.upperBound) / Double(blobs.count))
            }
            try notes.keep()
        }
    }

    /// In file order. `apply` is to empty the sink, which is used again.
    func readInOrder<Sink: OSMSink>(make: () -> Sink, apply: (inout Sink) throws -> Void) throws {
        try readNumbered(make: make) { sink, _ in try apply(&sink) }
    }

    /// `readInOrder` with the number of the blob in the file.
    func readNumbered<Sink: OSMSink>(make: () -> Sink, apply: (inout Sink, Int) throws -> Void) throws {
        try mapped { file in
            let all = try dataBlobs(in: file)
            guard !all.isEmpty else { return }
            let ring = BlockRing(make: make)
            let (numbers, notes) = try select(all, in: file, wanted: ring.wantedParts)
            try decode(numbers, of: all, in: ring, notes: notes, apply: apply)
        }
    }

    func readInOrder<Sink: OSMSink>(
        blobs chosen: Set<Int>,
        make: () -> Sink,
        apply: (inout Sink) throws -> Void
    ) throws {
        guard !chosen.isEmpty else { return }
        try mapped { file in
            let all = try dataBlobs(in: file)
            let ring = BlockRing(make: make)
            try decode(all.indices.filter(chosen.contains), of: all, in: ring, notes: nil) { sink, _ in try apply(&sink)
            }
        }
    }

    /// A sink per thread. Its blocks differ from run to run.
    func readConcurrently<Sink: OSMSink>(make: () -> Sink) throws -> [Sink] {
        var sinks = (0..<Machine.readers).map { _ in make() }
        try mapped { file in
            let all = try dataBlobs(in: file)
            guard !all.isEmpty else { return }
            let (numbers, notes) = try select(all, in: file, wanted: sinks[0].wantedParts)
            let blobs = numbers.map { all[$0] }
            guard !blobs.isEmpty else { return }
            try checkStop()
            let lanes = BlockLanes(blobs: blobs, notes: notes, shouldStop: shouldStop, progress: progress)
            try lanes.decode(into: &sinks)
            try notes.keep()
        }
        return sinks
    }

    private func mapped<Result>(_ body: (UnsafeRawBufferPointer) throws -> Result) throws -> Result {
        try Data(contentsOf: url, options: .alwaysMapped).withUnsafeBytes(body)
    }

    private func dataBlobs(in file: UnsafeRawBufferPointer) throws -> [UnsafeRawBufferPointer] {
        let blobs = try PBFBlobs.data(in: file)
        guard let header = PBFBlobs.header(in: file), PBFHeader.hasLocations(in: header),
            !BlobParts.isKnown(blobs, of: url)
        else { return blobs }
        if try RemovedNodes(blobs: blobs, checkStop: checkStop).areFound() { throw PBFError.removedNodes }
        return blobs
    }

    private func select(
        _ blobs: [UnsafeRawBufferPointer],
        in file: UnsafeRawBufferPointer,
        wanted: OSMParts
    ) throws -> (numbers: [Int], notes: BlobNotes) {
        let areSorted = PBFBlobs.header(in: file).map(PBFHeader.isSorted) ?? false
        return try BlobParts.select(blobs, of: url, wanted: wanted, areSorted: areSorted)
    }

    private func checkStop() throws {
        if shouldStop() || Task.isCancelled { throw CancellationError() }
    }

    private func decode<Sink: OSMSink>(
        _ numbers: [Int],
        of all: [UnsafeRawBufferPointer],
        in ring: BlockRing<Sink>,
        notes: BlobNotes?,
        apply: (inout Sink, Int) throws -> Void
    ) throws {
        guard !numbers.isEmpty else { return }
        try checkStop()
        var applied = 0
        try ring.decode(numbers.map { all[$0] }, notes: notes) { sink in
            try checkStop()
            try apply(&sink, numbers[applied])
            applied += 1
            progress(Double(applied) / Double(numbers.count))
        }
        try notes?.keep()
    }
}
