import Foundation

/// Decodes blocks ahead on several threads. Block `i` has slot `i % slots` once the one before it
/// there was used, so there is no lock. Arrays would share their reference counts between threads.
final class BlockRing<Sink: OSMSink>: @unchecked Sendable {
    private let slots: Int
    private let sinks: UnsafeMutablePointer<Sink>
    private let inflated: UnsafeMutablePointer<InflatedBlob>
    private let buffers: UnsafeMutablePointer<DecodeBuffers>
    private let failures: UnsafeMutablePointer<Error?>
    private let ready: [DispatchSemaphore]
    private let room: DispatchSemaphore
    private let claimed = Locked(0)
    private let isOver = Locked(false)
    private let running = DispatchGroup()

    init(make: () -> Sink) {
        // So far may the decoding be ahead of the use.
        slots = 2 * Machine.readers
        sinks = .allocate(capacity: slots)
        inflated = .allocate(capacity: slots)
        buffers = .allocate(capacity: slots)
        failures = .allocate(capacity: slots)
        for slot in 0..<slots {
            (sinks + slot).initialize(to: make())
            (inflated + slot).initialize(to: InflatedBlob())
            (buffers + slot).initialize(to: DecodeBuffers())
            (failures + slot).initialize(to: nil)
        }
        ready = (0..<slots).map { _ in DispatchSemaphore(value: 0) }
        room = DispatchSemaphore(value: slots)
    }

    deinit {
        sinks.deinitialize(count: slots).deallocate()
        inflated.deinitialize(count: slots).deallocate()
        buffers.deinitialize(count: slots).deallocate()
        failures.deinitialize(count: slots).deallocate()
    }

    var wantedParts: OSMParts { sinks[0].wantedParts }

    /// Calls `apply` for each block in file order, on this thread.
    func decode(
        _ blobs: [UnsafeRawBufferPointer],
        notes: BlobNotes?,
        apply: (inout Sink) throws -> Void
    ) throws {
        let workers = min(Machine.readers, blobs.count)
        start(blobs, workers: workers, notes: notes)
        // The file is unmapped after a throw.
        defer { stop(workers: workers) }
        for index in 0..<blobs.count {
            let slot = index % slots
            ready[slot].wait()
            if let failure = failures[slot] { throw failure }
            try apply(&sinks[slot])
            room.signal()
        }
    }

    /// Not the dispatch pool, which the work of `apply` needs.
    private func start(_ blobs: [UnsafeRawBufferPointer], workers: Int, notes: BlobNotes?) {
        nonisolated(unsafe) let blobs = blobs
        for _ in 0..<workers {
            running.enter()
            let worker = Thread { [self] in
                while let index = claim(below: blobs.count) {
                    fill(index % slots, from: blobs[index], blob: index, notes: notes)
                }
                running.leave()
            }
            worker.qualityOfService = .userInitiated
            worker.start()
        }
    }

    private func claim(below count: Int) -> Int? {
        room.wait()
        if isOver.withLock({ $0 }) { return nil }
        let index = claimed.takeNext()
        guard index < count else {
            room.signal()
            return nil
        }
        return index
    }

    private func fill(_ slot: Int, from blob: UnsafeRawBufferPointer, blob index: Int, notes: BlobNotes?) {
        do {
            try inflated[slot].inflate(blob)
            let held = try inflated[slot].withBytes {
                try BlockDecoder.decode($0, into: &sinks[slot], buffers: &buffers[slot])
            }
            try notes?.note(index, holds: held)
        } catch {
            failures[slot] = error
        }
        ready[slot].signal()
    }

    /// Frees the waiting threads. libdispatch traps on a semaphore left lower than at the start.
    private func stop(workers: Int) {
        isOver.withLock { $0 = true }
        for _ in 0..<(slots + workers) { room.signal() }
        running.wait()
    }
}
