import Foundation

/// Writing, moving and removing files, the only way in kmap. On Windows through `Win32File`: the
/// atomic write of Foundation closes the temporary file and opens it again to rename it, and a
/// scanner may take the file in between.
extension FileTools {
    /// Atomic: the old contents or the new, never half.
    static func write(_ data: Data, to url: URL) throws {
        #if os(Windows)
        try Win32File.writeAtomically(data, to: url)
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    /// As UTF-8.
    static func write(_ text: String, to url: URL) throws {
        try write(Data(text.utf8), to: url)
    }

    /// Atomic, by way of `part` beside it. A kill leaves no file of another name.
    static func write(_ data: Data, to url: URL, through part: URL) throws {
        #if os(Windows)
        try Win32File.writeAtomically(data, to: url, through: part)
        #else
        do {
            try fill(part, with: data)
            guard posixRename(part.path, url.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } catch {
            removeIfPresent(part)
            throw error
        }
        #endif
    }

    /// An empty file. Fails where there is one, also one made at the same moment.
    static func makeNew(_ url: URL) throws { try Data().write(to: url, options: .withoutOverwriting) }

    /// Not atomic, for a file that nobody reads yet.
    static func fill(_ url: URL, with data: Data) throws {
        let handle = try openForWriting(url, appending: false)
        do {
            try naming(url) { try handle.write(contentsOf: data) }
        } catch {
            try? handle.close()
            throw error
        }
        // A network disk may report only here that it is full.
        try naming(url) { try handle.close() }
    }

    /// Moves a file or a directory. Fails where the destination already exists.
    static func move(_ source: URL, to destination: URL) throws {
        #if os(Windows)
        try Win32File.move(source, to: destination)
        #else
        try FileManager.default.moveItem(at: source, to: destination)
        #endif
    }

    /// Renames within one volume, never copying: fails where `destination` is on another
    /// volume or already there, a dangling link included.
    /// - Parameter waiting: on Windows, try again while another process holds it.
    static func rename(_ source: URL, to destination: URL, waiting: Bool = true) throws {
        #if os(Windows)
        try Win32File.rename(source, to: destination, waiting: waiting)
        #elseif canImport(Darwin)
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) != 0 else { return }
        // exFAT has no such rename.
        guard errno == ENOTSUP else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try renameAfterLooking(source, to: destination)
        #else
        // glibc's renameat2 is not in Swift's headers.
        try renameAfterLooking(source, to: destination)
        #endif
    }

    /// Whether 2 existing paths are on 1 volume. False where unknown.
    static func sameVolume(_ a: URL, _ b: URL) -> Bool {
        #if os(Windows)
        guard let one = Win32File.volume(of: a.nativePath), let other = Win32File.volume(of: b.nativePath)
        else { return false }
        return one == other
        #else
        var one = stat()
        var other = stat()
        guard stat(a.path, &one) == 0, stat(b.path, &other) == 0 else { return false }
        return one.st_dev == other.st_dev
        #endif
    }

    /// `destination` is set aside until `fresh` is in place, and put back on a failure.
    static func replace(_ destination: URL, with fresh: URL, aside: (URL) -> URL = setAside) throws {
        try replace([(destination, fresh)], aside: aside)
    }

    /// All or none: the old ones are set aside until every new one is in place, and put back on a
    /// failure. A file does not replace a folder, which would remove the files in it.
    static func replace(_ pairs: [(destination: URL, fresh: URL)], aside: (URL) -> URL = setAside) throws {
        for pair in pairs where !isDirectory(pair.fresh) { try refuseFolder(at: pair.destination) }
        #if !os(Windows)
        // 1 file for 1 file is 1 atomic rename on the Unixes, with nothing set aside.
        if pairs.count == 1, let pair = pairs.first, !isDirectoryItself(pair.destination),
            !isDirectoryItself(pair.fresh)
        {
            return try replaceAtOnce(pair.destination, with: pair.fresh)
        }
        #endif
        var asides: [(destination: URL, aside: URL)] = []
        var landed: [(destination: URL, fresh: URL)] = []
        do {
            for pair in pairs where isTaken(pair.destination) {
                let kept = aside(pair.destination)
                removeIfPresent(kept)
                try move(pair.destination, to: kept)
                asides.append((pair.destination, kept))
            }
            for pair in pairs {
                try land(pair.fresh, at: pair.destination)
                landed.append(pair)
            }
        } catch {
            for pair in landed.reversed() { try? move(pair.destination, to: pair.fresh) }
            for pair in asides.reversed() { try? move(pair.aside, to: pair.destination) }
            throw error
        }
        for pair in asides { removeIfPresent(pair.aside) }
    }

    #if !os(Windows)
    private static func replaceAtOnce(_ destination: URL, with fresh: URL) throws {
        if posixRename(fresh.path, destination.path) == 0 { return }
        guard errno == EXDEV else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try copyBeside(fresh, destination) { beside in
            guard posixRename(beside.path, destination.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }
    #endif

    private static func land(_ fresh: URL, at destination: URL) throws {
        if (try? rename(fresh, to: destination)) != nil { return }
        try copyBeside(fresh, destination) { try rename($0, to: destination) }
    }

    /// From another volume: a half copied one is never under the name.
    private static func copyBeside(_ fresh: URL, _ destination: URL, _ putInPlace: (URL) throws -> Void) throws {
        let beside = copy(of: destination)
        defer { removeIfPresent(beside) }
        try copy(fresh, to: beside)
        try putInPlace(beside)
        removeIfPresent(fresh)
    }

    static func refuseFolder(at url: URL) throws {
        guard !isDirectoryItself(url) else { throw FolderInTheWay(folder: url) }
    }

    /// Endings that no person gives a file, unlike `.old`.
    private static let asideEnding = ".kmap-old", copyEnding = ".kmap-new"
    private static let copyMarkLength = 8
    private static let copyBlock = 8 << 20

    /// Where `replace` keeps the earlier one meanwhile.
    static func setAside(_ url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + asideEnding)
    }

    /// The name of the file that was set aside under `name`. Nil for any other name.
    static func original(ofAside name: String) -> String? {
        name.hasSuffix(asideEnding) ? String(name.dropLast(asideEnding.count)) : nil
    }

    /// Settles what a killed `replace` left. All or none here too: where 1 of those set aside has no
    /// new one, all go back, and such a one last: a set left halfway is still seen as one to put back.
    static func settleSetAside(of originals: [URL]) {
        let kept = originals.filter { isTaken(setAside($0)) }, missing = kept.filter { !isTaken($0) }
        guard !missing.isEmpty else { return removeIfPresent(kept.map(setAside)) }
        for original in kept.filter(isTaken) + missing {
            removeIfPresent(original)
            guard (try? move(setAside(original), to: original)) != nil else { return }
        }
    }

    /// Where a copy from another volume is made, to be renamed to `destination`.
    static func copy(of destination: URL) -> URL {
        destination.appendingPathExtension(UUID().uuidString.prefix(copyMarkLength) + copyEnding)
    }

    /// Whether `copy(of:)` made the name.
    static func isCopy(_ name: String) -> Bool {
        guard name.hasSuffix(copyEnding) else { return false }
        let marked = name.dropLast(copyEnding.count), mark = marked.suffix(copyMarkLength)
        return mark.count == copyMarkLength && mark.allSatisfy(\.isHexDigit)
            && marked.dropLast(copyMarkLength).last == "."
    }

    /// Removes the copies in a folder that a killed kmap left. Not while another may be at one.
    static func removeCopies(in folder: URL) {
        for entry in (try? entries(of: folder)) ?? [] where isCopy(entry.lastPathComponent) { removeIfPresent(entry) }
    }

    /// Copies a file or a folder that takes a while. A folder removed meanwhile is not made again.
    static func copy(_ source: URL, to destination: URL, shouldStop: () -> Bool) throws {
        guard !isDirectory(source) else {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
            for entry in try entries(of: source) {
                let place = destination.appendingPathComponent(entry.lastPathComponent)
                try copy(entry, to: place, shouldStop: shouldStop)
            }
            return
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try openForWriting(destination, appending: false)
        defer { try? output.close() }
        while try Pool.drained({
            if shouldStop() { throw CancellationError() }
            guard let block = try input.read(upToCount: copyBlock), !block.isEmpty else { return false }
            try naming(destination) { try output.write(contentsOf: block) }
            return true
        }) {}
        try naming(destination) { try output.close() }
    }

    /// The errors of an open file have no path, and get this one.
    static func naming(_ file: URL, _ body: () throws -> Void) throws {
        do {
            try body()
        } catch {
            let ns = error as NSError
            throw NSError(
                domain: ns.domain,
                code: ns.code,
                userInfo: ns.userInfo.merging([NSFilePathErrorKey: file.path]) { known, _ in known }
            )
        }
    }

    /// For writes that cannot be atomic: a download part, a join of parts, a log. Made where
    /// missing, at the end with `appending` and emptied otherwise. On Windows a file held by a
    /// scanner is tried again.
    static func openForWriting(_ url: URL, appending: Bool = true) throws -> FileHandle {
        func open() throws -> FileHandle {
            if !FileManager.default.fileExists(atPath: url.path) {
                // `createFile` gives no reason for a failure.
                try Data().write(to: url)
            }
            let handle = try FileHandle(forWritingTo: url)
            if appending { try handle.seekToEnd() } else { try handle.truncate(atOffset: 0) }
            return handle
        }
        #if os(Windows)
        return try FileRetry.attempt(isTransient: Win32File.foundationErrorIsTransient, open)
        #else
        return try open()
        #endif
    }

    /// Copies a file or a directory. Fails where the destination already exists.
    static func copy(_ source: URL, to destination: URL) throws {
        #if os(Windows)
        try Win32File.copy(source, to: destination)
        #else
        try FileManager.default.copyItem(at: source, to: destination)
        #endif
    }

    /// Removes a file, or a directory and everything in it.
    static func remove(_ url: URL) throws {
        #if os(Windows)
        try Win32File.remove(url)
        #else
        try FileManager.default.removeItem(at: url)
        #endif
    }

    /// Ignores errors.
    static func removeIfPresent(_ url: URL) {
        try? remove(url)
    }

    static func removeIfPresent(_ urls: [URL]) {
        #if os(Windows)
        Win32File.remove(urls)
        #else
        for url in urls { removeIfPresent(url) }
        #endif
    }

    #if !os(Windows)
    /// Another process may make `destination` between the look and the rename.
    private static func renameAfterLooking(_ source: URL, to destination: URL) throws {
        var held = stat()
        guard lstat(destination.path, &held) != 0 else { throw POSIXError(.EEXIST) }
        guard posixRename(source.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
    #endif
}

#if !os(Windows)
/// The C call, out of reach inside `FileTools`, whose own `rename` shadows it.
private func posixRename(_ from: String, _ to: String) -> Int32 {
    rename(from, to)
}
#endif
