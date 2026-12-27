import Foundation

/// The files a download keeps beside its destination while it runs: one `.partN` per
/// connection, a `.layout` recording how the ranges were cut, and at the end `.joined`, the
/// first bytes of the file, to which the parts are appended.
struct PartFiles {
    /// Per file at most.
    static let maxParts = 16
    private static let abandonedAfter: TimeInterval = 14 * .day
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

    /// Whether any part is on disk, whatever count the last run used.
    var hasParts: Bool { all.contains(where: FileTools.exists) }

    /// Removes the parts of downloads that will not be resumed, the newest older than `age`, with
    /// their layouts. A download under way stays.
    /// - Returns: the bytes freed.
    @discardableResult
    static func sweepAbandoned(
        in directory: URL,
        olderThan age: TimeInterval = abandonedAfter,
        now: Date = Date(),
        topOnly: Bool = false,
        whose isOwn: (URL) -> Bool = { _ in true }
    ) -> Int64 {
        let directory = FileTools.resolvingLinks(directory)
        let found: [URL]
        if topOnly {
            found = (try? FileTools.entries(of: directory)) ?? []
        } else {
            guard
                let walker = FileManager.default.enumerator(
                    at: directory,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            else { return 0 }
            found = walker.compactMap { $0 as? URL }
        }
        return sweepAbandoned(among: found, olderThan: age, now: now, whose: isOwn)
    }

    /// The same among what is listed already.
    static func sweepAbandoned(
        among found: [URL],
        olderThan age: TimeInterval = abandonedAfter,
        now: Date = Date(),
        whose isOwn: (URL) -> Bool
    ) -> Int64 {
        var freed: Int64 = 0
        let parts = found.filter {
            isPart($0) && isOwn($0) && FileTools.isRegularFile($0)
        }
        for (destination, parts) in Dictionary(grouping: parts, by: { $0.deletingPathExtension() }) {
            let layout = PartFiles(destination: destination).layout.lastPathComponent
            let data = parts.filter { $0.lastPathComponent != layout }
            func isAbandoned() -> Bool {
                (data.isEmpty ? parts : data).allSatisfy {
                    now.timeIntervalSince(FileTools.modified(of: $0) ?? now) > age
                }
            }
            // Checked again under the lock: a download may have begun meanwhile.
            guard isAbandoned() else { continue }
            Paths.ensure(Paths.locks)
            guard let lock = HeldLock(trying: DownloadLock.file(for: destination)), lock.isHeld, isAbandoned() else {
                continue
            }
            withExtendedLifetime(lock) {
                for url in parts {
                    freed += FileTools.size(of: url)
                    FileTools.removeIfPresent(url)
                }
            }
        }
        return freed
    }

    /// Removes whole downloads that a stopped run did not put in place. One in use by a kmap stays.
    /// - Returns: the bytes freed.
    static func sweepAbandoned(whole files: [URL], now: Date = Date()) -> Int64 {
        var freed: Int64 = 0
        for file in files {
            func isAbandoned() -> Bool {
                FileTools.modified(of: file).map { now.timeIntervalSince($0) > abandonedAfter } ?? false
            }
            guard FileTools.isRegularFile(file), isAbandoned() else { continue }
            Paths.ensure(Paths.locks)
            guard let lock = HeldLock(trying: DownloadLock.file(for: file)), lock.isHeld, isAbandoned() else {
                continue
            }
            withExtendedLifetime(lock) {
                freed += FileTools.size(of: file)
                FileTools.removeIfPresent(file)
            }
        }
        return freed
    }

    /// Whether `tail` ends a download's name: nothing, `.layout`, `.joined`, or `.part` and digits.
    static func isDownloadTail(_ tail: Substring) -> Bool {
        let part = tail.dropFirst(".part".count)
        return tail.isEmpty || tail == ".layout" || tail == ".joined"
            || (tail.hasPrefix(".part") && !part.isEmpty && part.allSatisfy { $0.isASCII && $0.isNumber })
    }

    func part(_ index: Int) -> URL { destination.appendingPathExtension("part\(index)") }

    /// Removes the parts and their layout.
    /// - Throws: where a part stays. It would be taken for one of the next copy.
    func discard() throws {
        try removeParts()
        FileTools.removeIfPresent(layout)
    }

    /// Parts resume only under the same layout: with another part count the same `.partN` starts at
    /// another byte, and another copy may differ only by date. Parts of another layout are removed
    /// and this one recorded. Old versions of kmap leave the joined file when they begin another
    /// copy, so it counts only with the mark in the record.
    /// - Throws: as `discard()`.
    func keepLayout(size: Int64, count: Int, lastModified: String? = nil) throws {
        let record = "\(size)/\(count)/\(lastModified ?? "")"
        let kept = recordedLayout
        if kept == record + Self.joining { return }
        // A record without the date, as in old versions of kmap, is of the same layout.
        if kept == record || kept == "\(size)/\(count)" {
            try Self.remove(joined)
        } else {
            try removeParts()
        }
        // Not atomic, which on Linux waits for the disk: a record cut short is of another layout.
        if kept != record { try? FileTools.fill(layout, with: Data((record + "\n").utf8)) }
    }

    /// The bytes on disk of each of `parts`, which are the whole file: all of a part in the joined
    /// file, or those of its own file. A part longer than its range cannot be, and goes.
    func held(of parts: [RangeSessionPart]) -> [Int64] {
        for part in parts where part.written > part.length { FileTools.removeIfPresent(part.url) }
        if FileTools.size(of: joined) > parts.reduce(0, { $0 + $1.length }) { FileTools.removeIfPresent(joined) }
        let joined = FileTools.size(of: joined)
        return parts.map { joined > $0.end ? $0.length : $0.written }
    }

    /// Joins `parts`, in order, into the destination. Each is removed once appended, so a large
    /// file is not on the disk twice. After an error or a stop the next run goes on from there.
    /// - Throws: `DownloadError.wrongLength` where a part does not have its bytes: 1 too long and 1
    /// too short may add up to the size of the file.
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

    private static func isPart(_ url: URL) -> Bool {
        isDownloadTail("." + url.pathExtension) && !url.pathExtension.isEmpty
    }

    /// Ignores a file that is not there.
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
