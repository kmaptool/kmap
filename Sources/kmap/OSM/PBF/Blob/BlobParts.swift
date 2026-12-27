import Foundation

/// The parts of each blob, by the order that the header states or from the first pass over a file.
/// The passes skip the blobs without the wanted ones.
enum BlobParts {
    private static let known = Locked<[String: KnownBlobs]>([:])

    /// The numbers of the blobs to read.
    static func select(
        _ blobs: [UnsafeRawBufferPointer],
        of url: URL,
        wanted: OSMParts,
        areSorted: Bool
    ) throws -> (numbers: [Int], notes: BlobNotes) {
        guard wanted != .all, let parts = try parts(blobs, of: url, areSorted: areSorted)
        else {
            return (
                Array(blobs.indices),
                .learning(BlobPartsLog(url: url, lengths: blobs.map(\.count), areSorted: areSorted))
            )
        }
        let numbers = blobs.indices.filter { !parts[$0].isDisjoint(with: wanted) }
        return (numbers, .known(numbers.map { parts[$0] }))
    }

    /// Whether an earlier pass had them all or found them by their order.
    static func isKnown(_ blobs: [UnsafeRawBufferPointer], of url: URL) -> Bool {
        guard let key = key(url), let file = known.withLock({ $0[key] }) else { return false }
        return file.describes(blobs)
    }

    static func keep(_ blobs: KnownBlobs, of url: URL) {
        guard let key = key(url) else { return }
        known.withLock { $0[key] = blobs }
    }

    /// Nil before a whole pass over a file without an order.
    private static func parts(
        _ blobs: [UnsafeRawBufferPointer],
        of url: URL,
        areSorted: Bool
    ) throws -> [OSMParts]? {
        if let key = key(url), let file = known.withLock({ $0[key] }), file.describes(blobs) { return file.parts }
        guard areSorted else { return nil }
        var sorted = SortedBlobs(blobs)
        guard let parts = try sorted.parts() else { return nil }
        keep(KnownBlobs(lengths: blobs.map(\.count), parts: parts), of: url)
        return parts
    }

    /// Not by the resource values of the URL, which are cached.
    private static func key(_ url: URL) -> String? {
        let path = FileTools.resolvingLinks(url).path
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
            let size = (attributes[.size] as? NSNumber)?.int64Value,
            let date = attributes[.modificationDate] as? Date
        else { return nil }
        return "\(path)|\(size)|\(date.timeIntervalSinceReferenceDate)"
    }
}
