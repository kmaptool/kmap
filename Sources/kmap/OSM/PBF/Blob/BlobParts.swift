import Foundation

/// The parts of each blob, from the first pass over a file. Later passes skip the blobs without the
/// wanted ones.
enum BlobParts {
    private static let known = Locked<[String: KnownBlobs]>([:])

    /// `log` is nil where blobs may be left out.
    static func select(
        _ blobs: [UnsafeRawBufferPointer],
        of url: URL,
        wanted: OSMParts
    ) -> (blobs: [UnsafeRawBufferPointer], log: BlobPartsLog?) {
        guard wanted != .all, let key = key(url), let file = known.withLock({ $0[key] }), file.describes(blobs)
        else { return (blobs, BlobPartsLog(url: url, lengths: blobs.map(\.count))) }
        return (blobs.indices.filter { !file.parts[$0].isDisjoint(with: wanted) }.map { blobs[$0] }, nil)
    }

    /// Whether a whole pass over them has ended.
    static func isKnown(_ blobs: [UnsafeRawBufferPointer], of url: URL) -> Bool {
        guard let key = key(url), let file = known.withLock({ $0[key] }) else { return false }
        return file.describes(blobs)
    }

    static func keep(_ blobs: KnownBlobs, of url: URL) {
        guard let key = key(url) else { return }
        known.withLock { $0[key] = blobs }
    }

    /// Not by the resource values of the URL, which are cached.
    private static func key(_ url: URL) -> String? {
        let path = url.resolvingSymlinksInPath().path
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
            let size = (attributes[.size] as? NSNumber)?.int64Value,
            let date = attributes[.modificationDate] as? Date
        else { return nil }
        return "\(path)|\(size)|\(date.timeIntervalSinceReferenceDate)"
    }
}
