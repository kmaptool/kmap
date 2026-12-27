import Foundation

/// A file on a server. Its ranges are kept: an estimate and a build read the same header and index.
final class RemoteFile: Sendable {
    private struct ByteRange: Hashable {
        let offset: Int64
        let count: Int
    }

    private struct Kept {
        let copy = RemoteCopy()
        var ranges: [ByteRange: Data] = [:]
    }

    private static let mostBytesKept = 32 << 20

    let url: URL
    private let kept = Locked(Kept())

    init(_ url: URL) {
        self.url = url
    }

    /// The one that the ranges kept are of.
    var copy: RemoteCopy { kept.withLock { $0.copy } }

    func bytes(
        at offset: Int64,
        count: Int,
        of copy: RemoteCopy,
        server: ServerRecord,
        log: Log
    ) async throws -> Data {
        let range = ByteRange(offset: offset, count: count)
        if let data = kept.withLock({ $0.copy === copy ? $0.ranges[range] : nil }) {
            server.answerCame(from: url)
            return data
        }
        let fresh = try await download(range, of: copy, Downloader(log: log, server: server))
        kept.withLock { kept in
            let bytes = kept.ranges.values.reduce(fresh.count) { $0 + $1.count }
            guard kept.copy === copy, bytes <= Self.mostBytesKept else { return }
            kept.ranges[range] = fresh
        }
        return fresh
    }

    /// Drops the kept ranges, as after one that does not make sense.
    func forget() {
        kept.withLock { $0 = Kept() }
    }

    /// Through a file: the downloader refuses an answer with the whole file before its body.
    private func download(_ range: ByteRange, of copy: RemoteCopy, _ downloader: Downloader) async throws -> Data {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-gedtm-\(UUID().uuidString)")
        defer {
            FileTools.removeIfPresent(file)
            FileTools.removeIfPresent(PartFiles(destination: file).part(0))
        }
        try await downloader.download(
            url: url,
            from: range.offset,
            count: Int64(range.count),
            of: copy,
            to: file,
            locking: false
        )
        return try Data(contentsOf: file)
    }
}
