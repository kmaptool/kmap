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
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        #else
        // glibc's renameat2 is not in Swift's headers: checked first, a race left open.
        var held = stat()
        guard lstat(destination.path, &held) != 0 else { throw POSIXError(.EEXIST) }
        guard posixRename(source.path, destination.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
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
            !isDirectoryItself(pair.fresh), posixRename(pair.fresh.path, pair.destination.path) == 0
        {
            return
        }
        #endif
        var asides: [(destination: URL, aside: URL)] = []
        var landed: [(destination: URL, fresh: URL)] = []
        do {
            for pair in pairs where exists(pair.destination) {
                let kept = aside(pair.destination)
                removeIfPresent(kept)
                try move(pair.destination, to: kept)
                asides.append((pair.destination, kept))
            }
            for pair in pairs {
                try move(pair.fresh, to: pair.destination)
                landed.append(pair)
            }
        } catch {
            for pair in landed.reversed() { try? move(pair.destination, to: pair.fresh) }
            for pair in asides.reversed() { try? move(pair.aside, to: pair.destination) }
            throw error
        }
        for pair in asides { removeIfPresent(pair.aside) }
    }

    static func refuseFolder(at url: URL) throws {
        guard !isDirectoryItself(url) else { throw FolderInTheWay(folder: url) }
    }

    /// Where `replace` keeps the earlier one meanwhile.
    static func setAside(_ url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".old")
    }

    /// Settles what a killed `replace` left: an old file without a new one goes back, one with a
    /// new one is removed.
    static func settleSetAside(in folder: URL) {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in entries where name.hasSuffix(".old") {
            let aside = folder.appendingPathComponent(name)
            let original = folder.appendingPathComponent(String(name.dropLast(".old".count)))
            if exists(original) { removeIfPresent(aside) } else { try? move(aside, to: original) }
        }
    }

    /// For writes that cannot be atomic: a download part, a join of parts, a log. Made where
    /// missing, at the end with `appending` and emptied otherwise. On Windows a file held by a
    /// scanner is tried again.
    static func openForWriting(_ url: URL, appending: Bool = true) throws -> FileHandle {
        func open() throws -> FileHandle {
            if !FileManager.default.fileExists(atPath: url.path) {
                guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
                    throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
                }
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

    /// Empties a directory without removing the directory itself.
    static func emptyDirectory(_ url: URL) {
        guard let items = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        else { return }
        for item in items { removeIfPresent(item) }
    }
}

#if !os(Windows)
/// The C call, out of reach inside `FileTools`, whose own `rename` shadows it.
private func posixRename(_ from: String, _ to: String) -> Int32 {
    rename(from, to)
}
#endif
