import Foundation

/// Gets tiles from the archives of a source, each archive once.
struct ViewfinderDownload {
    private static let connections = 4

    let source: ViewfinderDEM
    let logger: Log
    /// For the bytes on their way.
    let flight: Flight
    let runner: ProcessRunner
    private(set) var index: ViewfinderIndex
    private let server: ServerRecord
    let log: (String) -> Void
    /// The archives looked through.
    private var had: Set<URL> = []
    /// Why an archive did not come whole.
    private var troubles: [URL: Error] = [:]
    /// Why the server gets no more requests.
    private var serverFailure: Error?

    init(
        source: ViewfinderDEM,
        index: ViewfinderIndex,
        logger: Log,
        flight: Flight = Flight(),
        server: ServerRecord,
        runner: ProcessRunner,
        log: @escaping (String) -> Void
    ) {
        self.source = source
        self.index = index
        self.logger = logger
        self.flight = flight
        self.server = server
        self.runner = runner
        self.log = log
    }

    /// Tries each archive that should have the cell. The other tiles of an archive are kept too,
    /// and the index is corrected to what the archive had.
    /// - Parameter begins: called before each download.
    mutating func fetch(_ cell: DegreeCell, begins: () -> Void) async throws {
        if source.has(cell) { return }
        let archives = index.archives(of: cell)
        guard !archives.isEmpty else { throw ViewfinderTrouble.notCovered(cell) }
        guard let unpacker = Archive.current else { throw ViewfinderTrouble.noUnpacker(Archive.missingNote()) }
        try Paths.make(source.cacheDirectory)
        SweptOnce.sweep(source.cacheDirectory) {
            ViewfinderStaging.removeAbandoned(among: (try? FileTools.entries(of: $0)) ?? [], in: $0)
        }
        for archive in archives where serverFailure == nil && !had.contains(archive) && troubles[archive] == nil {
            do {
                try await take(archive, for: cell, unpacker, begins: begins)
            } catch {
                if error.isStop || Task.isCancelled { throw CancellationError() }
                if FileTools.isOutOfSpace(error) { throw error }
                log("\(archive.lastPathComponent): \(ErrorWords.of(error))")
                if serverFailure == nil { troubles[archive] = error }
            }
            if source.has(cell) { return }
        }
        // An archive looked through is listed with what it has, here or by another kmap.
        let left = index.archives(of: cell)
        // An archive that did not come is no proof of sea.
        if let serverFailure, left.contains(where: { !had.contains($0) && troubles[$0] == nil }) {
            throw ViewfinderTrouble.serverFails(cell, ErrorWords.of(serverFailure))
        }
        if let trouble = left.compactMap({ troubles[$0] }).last {
            throw ViewfinderTrouble.unreachable(cell, ErrorWords.of(trouble))
        }
        if !left.isEmpty { throw ViewfinderTrouble.noTile(cell) }
        throw ViewfinderTrouble.notInAnyArchive(cell)
    }

    /// Waits for another kmap with the same archive, which may bring the tile or find none.
    private mutating func take(
        _ url: URL,
        for cell: DegreeCell,
        _ unpacker: Archive,
        begins: () -> Void
    ) async throws {
        let name = url.lastPathComponent, downloader = Downloader(log: logger, server: server)
        let lock = try await downloader.holdingDownload(of: source.cacheDirectory.appendingPathComponent(name))
        defer { withExtendedLifetime(lock) {} }
        index.refresh(from: source)
        guard !source.has(cell), index.archives(of: cell).contains(url) else { return }
        begins()
        log("fetching \(name) for \(cell.name)")
        try await take(url, by: downloader, unpacker)
    }

    private mutating func take(_ url: URL, by downloader: Downloader, _ unpacker: Archive) async throws {
        let archive = ViewfinderStaging.archive(in: source.cacheDirectory)
        defer {
            FileTools.removeIfPresent(archive)
            try? PartFiles(destination: archive).discard()
        }
        flight.joined(downloader)
        defer { flight.left(downloader) }
        do {
            try await downloader.download(url: url, to: archive, connections: Self.connections, lockHeld: true)
        } catch {
            if !DownloadError.isOfTheFile(error) { serverFailure = error }
            throw error
        }
        let unpacked = try await ViewfinderUnpack(archive, for: source, with: unpacker, runner: runner, log: log)
        if let code = unpacked.stopCode { throw ViewfinderTrouble.unpackedInPart(url.lastPathComponent, code) }
        // A zone by the sea has fewer tiles than its rectangle.
        index.correct(url.absoluteString, to: unpacked.tiles, for: source)
        had.insert(url)
    }
}
