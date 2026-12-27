import Foundation

/// The MD5 of a file on disk.
enum FileMD5 {
    /// The block of the reading queue. The 2 threads take turns by a semaphore.
    private final class Handoff: @unchecked Sendable {
        var block: Data?
        var failure: Error?
    }

    private static let blockSize = 8 << 20

    /// By blocks, the next one read on another queue while the current one is hashed.
    /// `shouldStop` is checked between blocks, as a large extract takes minutes.
    static func of(
        _ url: URL,
        shouldStop: () -> Bool = { false },
        progress: ((Double) -> Void)? = nil
    ) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let total = Double(FileTools.size(of: url))
        var hasher = MD5()
        var done: Double = 0

        let queue = DispatchQueue(label: "kmap.md5.read")
        let handoff = Handoff()

        var current = try handle.read(upToCount: blockSize)
        while let block = current, !block.isEmpty {
            let ready = DispatchSemaphore(value: 0)
            queue.async {
                do { handoff.block = try handle.read(upToCount: blockSize) } catch { handoff.failure = error }
                ready.signal()
            }
            hasher.update(block)
            done += Double(block.count)
            if total > 0 { progress?(done / total) }
            ready.wait()
            if shouldStop() { throw CancellationError() }
            if let failure = handoff.failure { throw failure }
            current = handoff.block
        }
        return hasher.finalizeHex()
    }
}
