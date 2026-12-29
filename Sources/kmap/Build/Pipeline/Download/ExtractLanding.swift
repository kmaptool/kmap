import Foundation

/// A copy of an extract just fetched, beside the cached one until it is checked.
struct ExtractLanding {
    static let ending = "new"

    let source: URL
    let destination: URL
    let checksumURL: URL?
    let hash: (URL) throws -> String

    var file: URL { Self.file(for: destination) }

    /// Every kmap fetching it holds its lock.
    static func file(for destination: URL) -> URL { destination.appendingPathExtension(ending) }

    /// Whether the whole file is there. A run stopped during its check leaves one.
    /// - Parameter published: the checksum, where there is one.
    func isWhole(_ published: String?) throws -> Bool {
        guard let published, FileTools.exists(file), !PartFiles(destination: file).hasParts else { return false }
        return try hash(file) == published
    }

    /// One that fails is removed, or it would take the place of the copy in the cache.
    /// - Returns: the checksum; nil where none is published.
    func check(_ published: String?) async throws -> String? {
        var expected = published
        // A mirror that hung before the download may answer after it.
        if expected == nil { expected = await publishedNow() }
        guard let expected else {
            if PBFReader(url: file).opensAsAnExtract() { return nil }
            FileTools.removeIfPresent(file)
            throw DownloadError.wrongKind(source.lastPathComponent)
        }
        let found = try hash(file)
        // Or it was published during the download, and `published` is of the file before.
        if found == expected { return found }
        if await publishedNow() == found { return found }
        FileTools.removeIfPresent(file)
        throw DownloadError.checksumMismatch(expected: expected, got: found)
    }

    func settle() throws {
        try SuspectExtract.holding(destination) {
            // Where the older copy cannot be replaced it is kept, and so is its stamp.
            try FileReplacement.replace(destination, with: file)
            CacheStamp.remove(besides: destination)
        }
        // A damaged copy set aside is not wanted any more.
        SuspectExtract.settle(besides: destination)
    }

    private func publishedNow() async -> String? {
        guard let checksumURL else { return nil }
        return await PublishedMD5.fetch(checksumURL)
    }
}
