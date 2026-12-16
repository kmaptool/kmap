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
            let (blobs, log) = BlobParts.select(try dataBlobs(in: file), of: url, wanted: sink.wantedParts)
            for first in stride(from: 0, to: blobs.count, by: width) {
                let range = first..<min(first + width, blobs.count)
                try checkStop()
                try batch.inflate(blobs[range])
                for i in range {
                    // Not inside `log?.note`, where it is skipped without a log.
                    let held = try batch.decode(i - first, into: &sink, buffers: &buffers)
                    log?.note(i, holds: held)
                }
                progress(Double(range.upperBound) / Double(blobs.count))
            }
            log?.keep()
        }
    }

    /// In file order. `apply` is to empty the sink, which is used again.
    func readInOrder<Sink: OSMSink>(make: () -> Sink, apply: (inout Sink) throws -> Void) throws {
        try mapped { file in
            let all = try dataBlobs(in: file)
            guard !all.isEmpty else { return }
            let ring = BlockRing(make: make)
            let (blobs, log) = BlobParts.select(all, of: url, wanted: ring.wantedParts)
            try decode(blobs, in: ring, log: log, apply: apply)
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
            let blobs = all.indices.filter(chosen.contains).map { all[$0] }
            let ring = BlockRing(make: make)
            try decode(blobs, in: ring, log: nil, apply: apply)
        }
    }

    /// A sink per thread. Its blocks differ from run to run.
    func readConcurrently<Sink: OSMSink>(make: () -> Sink) throws -> [Sink] {
        var sinks = (0..<Machine.readers).map { _ in make() }
        try mapped { file in
            let all = try dataBlobs(in: file)
            guard !all.isEmpty else { return }
            let (blobs, log) = BlobParts.select(all, of: url, wanted: sinks[0].wantedParts)
            guard !blobs.isEmpty else { return }
            try checkStop()
            let lanes = BlockLanes(blobs: blobs, log: log, shouldStop: shouldStop, progress: progress)
            try lanes.decode(into: &sinks)
            log?.keep()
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

    private func checkStop() throws {
        if shouldStop() || Task.isCancelled { throw CancellationError() }
    }

    private func decode<Sink: OSMSink>(
        _ blobs: [UnsafeRawBufferPointer],
        in ring: BlockRing<Sink>,
        log: BlobPartsLog?,
        apply: (inout Sink) throws -> Void
    ) throws {
        guard !blobs.isEmpty else { return }
        try checkStop()
        var applied = 0
        try ring.decode(blobs, log: log) { sink in
            try checkStop()
            try apply(&sink)
            applied += 1
            progress(Double(applied) / Double(blobs.count))
        }
        log?.keep()
    }
}
