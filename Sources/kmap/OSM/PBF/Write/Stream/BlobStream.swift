import Foundation

/// Writes batches of blobs in the order of `submit`, built and deflated on any free core.
final class BlobStream {
    private static let leastPending = 8

    /// The limit of batches in memory, for all the streams.
    private static let room = DispatchSemaphore(value: max(leastPending, Machine.cores))

    private static let compressors = DispatchQueue(
        label: "kmap.pbf.compress",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private(set) var landed = false

    private let url: URL
    /// An unfinished file must not pass for a whole one.
    private let partial: URL
    private let file: BlobFile
    private let unfinished: UnfinishedFiles
    private let queue: DispatchQueue
    private let inFlight = DispatchGroup()
    private var tickets = 0
    private var isFinished = false

    init(to url: URL, unfinished: UnfinishedFiles = .shared) throws {
        try FileReplacement.refuseFolder(at: url)
        self.url = url
        partial = Self.aside(url, "partial")
        file = try BlobFile(partial)
        self.unfinished = unfinished
        unfinished.add(partial)
        queue = DispatchQueue(label: "kmap.pbf.\(url.lastPathComponent)")
    }

    /// Waits, as a batch may be writing to the file.
    deinit {
        defer { unfinished.forget(partial) }
        guard !landed else { return }
        inFlight.wait()
        try? file.close()
        FileTools.removeIfPresent(partial)
    }

    var failure: Error? { file.failure }

    /// Waits while too many batches are in memory. For 1 thread.
    func submit(_ make: @escaping () -> [BlobPiece]) {
        Self.room.wait()
        let ticket = tickets
        tickets += 1
        inFlight.enter()
        nonisolated(unsafe) let make = make
        // Not `self`: a stream released last by a batch might not remove its file before the exit.
        Self.compressors.async { [file, queue, inFlight] in
            let packed = PackedBlobs(make())
            queue.async {
                for _ in 0..<file.take(packed, ticket: ticket) {
                    Self.room.signal()
                    inFlight.leave()
                }
            }
        }
    }

    /// Also throws the first failure of a write.
    func finish() throws {
        guard !isFinished else { return }
        isFinished = true
        inFlight.wait()
        queue.sync { file.flush() }
        if let failure { throw failure }
        try file.close()
        guard unfinished.forget(partial) else { throw CancellationError() }
        try FileReplacement.replace(url, with: partial) { Self.aside($0, "old") }
        landed = true
    }

    private static func aside(_ url: URL, _ word: String) -> URL {
        url.deletingLastPathComponent()
            .appendingPathComponent("\(url.lastPathComponent).\(UUID().uuidString.prefix(8)).\(word)")
    }
}
