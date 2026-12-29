import Foundation

#if os(Windows)
import WinSDK
#endif

/// The file operations of kmap. All writes, moves and removals go through here. On Windows they use
/// `Win32File`: the atomic write of Foundation closes the temporary file and opens it again to
/// rename it, and a scanner may take the file in between.
enum FileTools {
    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// Whether the name is taken, also by a link to nothing.
    static func isTaken(_ url: URL) -> Bool {
        #if os(Windows)
        Win32Path.attributes(of: url.nativePath) != nil
        #else
        var held = stat()
        return lstat(url.path, &held) == 0
        #endif
    }

    static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Links are not followed.
    static func isDirectoryItself(_ url: URL) -> Bool {
        #if os(Windows)
        type(of: url) == .typeDirectory
        #else
        var held = stat()
        return lstat(url.path, &held) == 0 && held.st_mode & S_IFMT == S_IFDIR
        #endif
    }

    /// Links are not followed. The resource values of a directory walk trap on Windows on a file of
    /// 2 to 4 GB.
    static func isRegularFile(_ url: URL) -> Bool {
        #if os(Windows)
        type(of: url) == .typeRegular
        #else
        (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
        #endif
    }

    /// On Windows `isExecutableFile` goes by the extension and accepts missing paths, and
    /// `fileExists` rejects app execution aliases, which are reparse points. `ProgramSearch` adds
    /// the extension.
    static func isExecutable(_ path: String) -> Bool {
        #if os(Windows)
        guard let attributes = Win32Path.attributes(of: path) else { return false }
        return attributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) == 0
        #else
        return FileManager.default.isExecutableFile(atPath: path)
        #endif
    }

    /// Links are not followed. URL resource values trap on Windows on a file of 2 to 4 GB.
    static func type(of url: URL) -> FileAttributeType? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
    }

    /// Of the target of a link.
    static func size(of url: URL) -> Int64 { (attributes(of: url)?[.size] as? NSNumber)?.int64Value ?? 0 }

    /// Of the target of a link.
    static func modified(of url: URL) -> Date? { attributes(of: url)?[.modificationDate] as? Date }

    /// `url` itself where it does not open. On Windows Foundation turns `\\?\UNC\server\share` into
    /// a relative path and traps on a volume without a drive letter.
    static func resolvingLinks(_ url: URL) -> URL {
        #if os(Windows)
        guard var final = Win32Path.final(of: url.nativePath) else { return url }
        if final.hasPrefix(#"\\?\UNC\"#) {
            final = #"\\"# + final.dropFirst(8)
        } else if final.hasPrefix(#"\\?\"#) {
            final = String(final.dropFirst(4))
        }
        return URL(fileURLWithPath: final)
        #else
        return url.resolvingSymlinksInPath()
        #endif
    }

    /// Atomic: the old contents or the new, never half.
    static func write(_ data: Data, to url: URL) throws {
        #if os(Windows)
        try Win32AtomicWrite.write(data, to: url)
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }

    /// As UTF-8.
    static func write(_ text: String, to url: URL) throws {
        try write(Data(text.utf8), to: url)
    }

    /// Atomic, by way of `part` beside it, so that a kill leaves no file of another name.
    static func write(_ data: Data, to url: URL, through part: URL) throws {
        #if os(Windows)
        try Win32AtomicWrite.write(data, to: url, through: part)
        #else
        do {
            try fill(part, with: data)
            try POSIXRename.replacing(part, to: url)
        } catch {
            removeIfPresent(part)
            throw error
        }
        #endif
    }

    /// An empty file. Fails where one exists, also one made at the same moment.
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

    /// For writes that cannot be atomic: a download part, a join of parts, a log. Created where
    /// missing, emptied without `appending`. On Windows a file held by a scanner is tried again.
    static func openForWriting(_ url: URL, appending: Bool = true) throws -> FileHandle {
        func open() throws -> FileHandle {
            // `createFile` gives no reason for a failure.
            if !exists(url) { try Data().write(to: url) }
            let handle = try FileHandle(forWritingTo: url)
            if appending { try handle.seekToEnd() } else { try handle.truncate(atOffset: 0) }
            return handle
        }
        #if os(Windows)
        return try FileRetry.attempt(isTransient: Win32FileFailure.isTransientInFoundation, open)
        #else
        return try open()
        #endif
    }

    /// Adds the path to the errors of an open file, which have none.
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

    /// Foundation's `linkItem` makes a symbolic link on Windows.
    static func hardLink(_ file: URL, at link: URL) -> Bool {
        #if os(Windows)
        file.nativePath.withCString(encodedAs: UTF16.self) { wideFile in
            link.nativePath.withCString(encodedAs: UTF16.self) { CreateHardLinkW($0, wideFile, nil) }
        }
        #else
        (try? FileManager.default.linkItem(at: file, to: link)) != nil
        #endif
    }

    /// Fails where the destination exists.
    static func move(_ source: URL, to destination: URL) throws {
        #if os(Windows)
        try Win32File.move(source, to: destination)
        #else
        try FileManager.default.moveItem(at: source, to: destination)
        #endif
    }

    /// Without a copy: fails where `destination` is on another volume or taken, also by a link to
    /// nothing.
    /// - Parameter waiting: on Windows, try again while another process holds the file.
    static func rename(_ source: URL, to destination: URL, waiting: Bool = true) throws {
        #if os(Windows)
        try Win32File.rename(source, to: destination, waiting: waiting)
        #else
        try POSIXRename.toFreeName(source, to: destination)
        #endif
    }

    /// Of a link, copies the target, as a relative one would lead elsewhere from the new place.
    /// Fails where the destination exists.
    static func copy(_ source: URL, to destination: URL) throws {
        #if os(Windows)
        try Win32File.copy(source, to: destination)
        #else
        let item = resolvingLinks(source)
        guard type(of: item) != .typeSymbolicLink else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: source.path])
        }
        try FileManager.default.copyItem(at: item, to: destination)
        do { try CopiedLinks.keepTargets(in: destination, copiedFrom: item) } catch {
            removeIfPresent(destination)
            throw error
        }
        #endif
    }

    static func remove(_ url: URL) throws {
        #if os(Windows)
        try Win32File.remove(url)
        #else
        try FileManager.default.removeItem(at: url)
        #endif
    }

    /// Ignores errors.
    static func removeIfPresent(_ url: URL) { try? remove(url) }

    static func removeIfPresent(_ urls: [URL]) {
        #if os(Windows)
        Win32File.remove(urls)
        #else
        for url in urls { removeIfPresent(url) }
        #endif
    }

    private static func attributes(of url: URL) -> [FileAttributeKey: Any]? {
        func isLink(_ found: [FileAttributeKey: Any]?) -> Bool {
            found?[.type] as? FileAttributeType == .typeSymbolicLink
        }
        let own = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard isLink(own) else { return own }
        // A link to nothing leads to itself.
        let real = try? FileManager.default.attributesOfItem(atPath: resolvingLinks(url).path)
        return isLink(real) ? nil : real
    }
}
