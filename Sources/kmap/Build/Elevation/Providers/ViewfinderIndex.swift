import Foundation

/// Which archive has which cells.
struct ViewfinderIndex {
    private static let pageTimeout: TimeInterval = 60

    /// The names of the tiles, by the URL of the archive.
    var entries: [String: [String]] = [:]
    /// False for a file without its last line: cut short, or not written by kmap.
    private(set) var isWhole = true

    init(entries: [String: [String]] = [:]) {
        self.entries = entries
    }

    /// An archive in brackets, then its tiles, 1 a line. Nil for a file without archives.
    init?(contentsOf url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        var archive: String?
        let rows = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        for row in rows {
            if row.isEmpty || row.hasPrefix("#") { continue }
            if row.hasPrefix("["), row.hasSuffix("]") {
                archive = Self.archive(String(row.dropFirst().dropLast()))?.absoluteString
                if let archive { entries[archive] = entries[archive] ?? [] }
            } else if let archive {
                entries[archive, default: []].append(row)
            }
        }
        if entries.isEmpty { return nil }
        isWhole = rows.last == lastLine
    }

    /// Of the coverage page. Nil for a page cut short or without archives.
    init?(coverage data: Data, at page: URL) {
        guard ViewfinderCoverage.isWhole(data) else { return nil }
        // The page names no charset, and the part read is ASCII. Foundation on Linux does not
        // decode Latin-1 of this size.
        entries = ViewfinderCoverage.archives(on: CodePage.latin1(data), at: page)
        if entries.isEmpty { return nil }
    }

    private var lastLine: String { "# \(entries.count) archives" }

    /// The one kept, or a new one from the coverage page.
    /// - Parameter server: of the run. The archives are beside the page.
    static func open(
        for source: ViewfinderDEM,
        server: ServerRecord,
        log: (String) -> Void
    ) async throws -> ViewfinderIndex {
        let kept = ViewfinderIndex(contentsOf: source.indexFile)
        if let kept, kept.isWhole { return kept }
        guard let page = source.coveragePage else { throw ViewfinderTrouble.noIndex(source) }
        log("building the Viewfinder coverage index for \(source.sourceID)")
        Paths.ensure(Paths.hgtCache)
        // The page comes compressed, without the length the downloader needs.
        let data = try? await Retry.repeating { try await Fetch.data(page, timeout: pageTimeout) }
        if data != nil { server.answerCame(from: page) }
        guard let data, let index = ViewfinderIndex(coverage: data, at: page) else {
            try Task.checkCancellation()
            guard let kept else { throw ViewfinderTrouble.noIndex(source) }
            return kept
        }
        try? index.save(for: source)
        log("indexed \(index.entries.count) Viewfinder archive(s) for \(source.sourceID)")
        return index
    }

    /// Nil for a link that is not to a .zip of a server.
    static func archive(_ link: String, at page: URL? = nil) -> URL? {
        guard !link.isEmpty, let url = URL(string: link, relativeTo: page)?.absoluteURL,
            url.scheme == "http" || url.scheme == "https", url.pathExtension.lowercased() == "zip"
        else { return nil }
        return url
    }

    /// In the same order every time.
    func archives(of cell: DegreeCell) -> [URL] {
        let name = cell.name
        return entries.filter { $0.value.contains(name) }.keys.sorted().compactMap { Self.archive($0) }
    }

    /// Takes over what other kmaps have corrected.
    mutating func refresh(from source: ViewfinderDEM) {
        if let kept = ViewfinderIndex(contentsOf: source.indexFile), kept.isWhole { self = kept }
    }

    /// Saves which tiles an archive has.
    mutating func correct(_ archive: String, to tiles: [String], for source: ViewfinderDEM) {
        guard entries[archive]?.sorted() != tiles.sorted() else { return }
        Paths.ensure(Paths.locks)
        FileLock.holding(FolderLock.url("index-", for: source.cacheDirectory)) {
            refresh(from: source)
            entries[archive] = tiles.sorted()
            try? save(for: source)
        }
    }

    func save(for source: ViewfinderDEM) throws {
        try FileTools.write(text(for: source), to: source.indexFile)
    }

    func text(for source: ViewfinderDEM) -> String {
        var text = "# \(source.directoryName) index file, VERSION=\(source.indexVersion)\n"
        for archive in entries.keys.sorted() {
            text += "[\(archive)]\n"
            for tile in entries[archive] ?? [] { text += "\(tile)\n" }
        }
        return isWhole ? text + lastLine + "\n" : text
    }
}
