import Foundation

/// The chunks of GEDTM30 under the cells, by range in lanes.
struct GEDTMDownload: BuildStep {
    let context: BuildContext
    let source: GEDTM30
    /// Of the index that the places are from.
    let copy: RemoteCopy
    /// Called before the first download.
    let begins: @Sendable () -> Void

    /// Only what is missing: a chunk on disk is whole. What came before a failure is kept.
    /// - Returns: what ended the download early. Throws only for what ends the build.
    func run(_ spans: [GEDTM30Span], report: ProgressReport) async throws -> Error? {
        let chunks = spans.filter { !source.chunks.has($0) }
        guard !chunks.isEmpty else { return nil }
        let weight = chunks.reduce(0) { $0 + $1.count }
        log.step("fetching \(chunks.count) \(source.label) tile(s), \(Fmt.bytes(Int64(weight)))")
        begins()
        let fetched = Counter(), flight = Flight()
        let watch = FetchWatch(board: board, source: source.label, total: chunks.count, flight: flight, report: report)
        do {
            try await watch.during({ fetched.value }) {
                try await TaskLanes.run(chunks.count, atOnce: ElevationFetch.lanes) { index in
                    try await fetch(chunks[index], flight)
                    fetched.increment()
                }
            }
            return nil
        } catch {
            try control.rethrowIfFinal(error)
            return error
        }
    }

    private func fetch(_ span: GEDTM30Span, _ flight: Flight) async throws {
        let downloader = Downloader(log: log, server: control.servers)
        flight.joined(downloader)
        defer { flight.left(downloader) }
        try await downloader.download(
            url: source.url,
            from: span.offset,
            count: Int64(span.count),
            of: copy,
            to: source.chunks.file(span),
            locking: false
        )
    }
}
