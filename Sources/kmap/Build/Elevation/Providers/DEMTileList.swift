import Foundation

/// The list of the cells a source has, kept on disk.
struct DEMTileList {
    /// Requested again when older.
    private static let maxAge: TimeInterval = 30 * 86400
    /// How long the old list serves after a refresh that failed.
    private static let retryAfter: TimeInterval = 86400

    let source: any DEMTileSource

    private var file: URL {
        Paths.cache.appendingPathComponent("dem-index", isDirectory: true)
            .appendingPathComponent(source.tileListCacheName)
    }

    /// A list without a date, or with one ahead of the clock, is stale.
    static func isStale(modified: Date?, now: Date) -> Bool {
        guard let modified else { return true }
        let age = now.timeIntervalSince(modified)
        return age < 0 || age > maxAge
    }

    /// Dates the list so that it is stale after `retryAfter`.
    static func postpone(_ file: URL, from now: Date) {
        let date = now.addingTimeInterval(retryAfter - maxAge)
        try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    }

    /// Nil where there is no list, on disk or from the source.
    func cells() async -> Set<DegreeCell>? {
        let kept = kept()
        if let kept, !Self.isStale(modified: FileTools.modified(of: file), now: Date()) { return kept }
        guard let url = source.tileListURL else { return kept }
        // With an old list to fall back on 1 try is enough.
        let data =
            kept == nil
            ? try? await Retry.repeating({ try await Fetch.data(url) })
            : try? await Fetch.data(url)
        guard let data, let cells = cells(in: data) else {
            // A stop is no failure of the server.
            if kept != nil, !Task.isCancelled { Self.postpone(file, from: Date()) }
            return kept
        }
        Folders.ensure(file.deletingLastPathComponent())
        try? FileTools.write(data, to: file)
        return cells
    }

    private func kept() -> Set<DegreeCell>? {
        (try? Data(contentsOf: file)).flatMap(cells(in:))
    }

    private func cells(in data: Data) -> Set<DegreeCell>? {
        guard source.isWholeTileList(data), let text = String(data: data, encoding: .utf8) else { return nil }
        let cells = source.parseTileList(text)
        return cells.isEmpty ? nil : cells
    }
}
