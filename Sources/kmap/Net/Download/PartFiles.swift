import Foundation

/// The files of a running download, beside its destination: one `.partN` per connection, a
/// `.layout` with the ranges, and at the end `.joined`, the start of the file, to which the parts
/// are appended.
struct PartFiles {
    static let maxParts = 16
    /// The mark in the layout of a download whose parts are being joined.
    private static let joining = "/joining"
    private static let joinBlock = 8 << 20

    let destination: URL

    var layout: URL { destination.appendingPathExtension("layout") }

    private var joined: URL { destination.appendingPathExtension("joined") }

    private var recordedLayout: String? {
        (try? String(contentsOf: layout, encoding: .utf8))?.trimmingCharacters(in: .newlines)
    }

    private var all: [URL] { (0..<Self.maxParts).map(part) + [joined] }

    /// With any count of connections.
    var hasParts: Bool { all.contains(where: FileTools.exists) }

    /// Whether `tail` is an ending of the files of a download: empty, `.layout`, `.joined`, or
    /// `.part` and digits.
    static func isDownloadTail(_ tail: Substring) -> Bool {
        let part = tail.dropFirst(".part".count)
        return tail.isEmpty || tail == ".layout" || tail == ".joined"
            || (tail.hasPrefix(".part") && !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber })
    }

    /// Whether a file has such an ending.
    static func isPart(_ url: URL) -> Bool {
        isDownloadTail("." + url.pathExtension) && !url.pathExtension.isEmpty
    }

    func part(_ index: Int) -> URL { destination.appendingPathExtension("part\(index)") }

    /// Removes the parts and their layout.
    /// - Throws: where a part stays, as it would count as one of the next copy.
    func discard() throws {
        try removeParts()
        FileTools.removeIfPresent(layout)
    }

    /// Parts resume only under the same layout, as another part count shifts the ranges, and
    /// another copy may differ only by date. Parts of another layout are removed and the new layout
    /// is recorded. A joined file counts only with the mark in the record, as old versions of kmap
    /// leave it when they begin another copy.
    /// - Throws: as `discard()`.
    func keepLayout(size: Int64, count: Int, lastModified: String? = nil) throws {
        let record = "\(size)/\(count)/\(lastModified ?? "")"
        let kept = recordedLayout
        if kept == record + Self.joining { return }
        // A record without the date, as in old versions of kmap, has the same layout.
        if kept == record || kept == "\(size)/\(count)" {
            try Self.remove(joined)
        } else {
            try removeParts()
        }
        // Not atomic, as that waits for the disk on Linux. A record cut short counts as another
        // layout.
        if kept != record { try? FileTools.fill(layout, with: Data((record + "\n").utf8)) }
    }

    /// The bytes of each part on disk, in the joined file or in its own. A part longer than its
    /// range is damaged and removed.
    func held(of parts: [RangeSessionPart]) -> [Int64] {
        for part in parts where part.written > part.length { FileTools.removeIfPresent(part.url) }
        if FileTools.size(of: joined) > parts.reduce(0, { $0 + $1.length }) { FileTools.removeIfPresent(joined) }
        let joined = FileTools.size(of: joined)
        return parts.map { joined > $0.end ? $0.length : $0.written }
    }

    /// Joins `parts`, in order, into the destination. Each is removed once appended, so a large
    /// file is not on the disk twice. After an error or a stop the next run continues.
    /// - Throws: `DownloadError.wrongLength` where a part has another length, as errors of 2 parts
    ///   may cancel out in the total.
    func assemble(_ parts: [RangeSessionPart], shouldStop: () -> Bool = { false }) throws {
        for part in parts where part.written > part.length {
            throw DownloadError.wrongLength(expected: part.length, got: part.written)
        }
        for (part, held) in zip(parts, held(of: parts)) where held != part.length {
            throw DownloadError.wrongLength(expected: part.length, got: held)
        }
        if parts.count > 1 {
            if !FileTools.exists(joined) {
                try markJoining()
                try FileTools.move(parts[0].url, to: joined)
            }
            try join(parts, shouldStop: shouldStop)
            let whole = parts.reduce(0) { $0 + $1.length }, got = FileTools.size(of: joined)
            if got != whole { throw DownloadError.wrongLength(expected: whole, got: got) }
        }
        FileTools.removeIfPresent(destination)
        try FileTools.move(parts.count > 1 ? joined : parts[0].url, to: destination)
    }

    /// Ignores a missing file.
    private static func remove(_ url: URL) throws {
        do { try FileTools.remove(url) } catch { if FileTools.exists(url) { throw error } }
    }

    private func removeParts() throws { try all.forEach(Self.remove) }

    private func markJoining() throws {
        guard let record = recordedLayout, !record.hasSuffix(Self.joining) else { return }
        try FileTools.fill(layout, with: Data((record + Self.joining + "\n").utf8))
    }

    private func join(_ parts: [RangeSessionPart], shouldStop: () -> Bool) throws {
        for part in parts {
            if FileTools.size(of: joined) <= part.end { try append(part, shouldStop: shouldStop) }
            FileTools.removeIfPresent(part.url)
        }
    }

    /// Appends the bytes of a part that are not in `joined` yet.
    private func append(_ part: RangeSessionPart, shouldStop: () -> Bool) throws {
        let out = try FileTools.openForWriting(joined, appending: true)
        defer { try? out.close() }
        let input = try FileHandle(forReadingFrom: part.url)
        defer { try? input.close() }
        try input.seek(toOffset: try out.offset() - UInt64(part.start))
        while try Pool.drained({
            guard let block = try input.read(upToCount: Self.joinBlock), !block.isEmpty else { return false }
            if shouldStop() { throw CancellationError() }
            try FileTools.naming(joined) { try out.write(contentsOf: block) }
            return true
        }) {}
        // A network disk may report only here that it is full.
        try FileTools.naming(joined) { try out.close() }
    }
}
