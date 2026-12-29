#if os(Windows)
import Foundation
import WinSDK

/// Moves, copies and removes files by the Win32 API, with the retries of `FileRetry`.
enum Win32File {
    /// Fails where the destination exists. `MoveFileExW` moves a file to another volume but refuses
    /// a folder with ERROR_ACCESS_DENIED, so a folder is copied and removed here.
    static func move(_ source: URL, to destination: URL) throws {
        let from = source.nativePath
        let folder = destination.deletingLastPathComponent().nativePath
        if Win32Path.isDirectory(from), Win32Path.volume(of: from) != Win32Path.volume(of: folder) {
            try copyTree(from, to: destination.nativePath)
            // The copy is whole, so a failure to remove the source is ignored.
            try? removeTree(from)
            return
        }
        try retrying { try move("move", from, to: destination.nativePath, flags: DWORD(MOVEFILE_COPY_ALLOWED)) }
    }

    /// Fails where the destination is on another volume or exists.
    static func rename(_ source: URL, to destination: URL, waiting: Bool = true) throws {
        try retrying(waiting) { try move("rename", source.nativePath, to: destination.nativePath, flags: 0) }
    }

    /// Fails where the destination exists.
    static func copy(_ source: URL, to destination: URL) throws {
        let from = source.nativePath
        let to = destination.nativePath
        if Win32Path.isDirectory(from) { return try copyTree(from, to: to) }
        try retrying { try copyFile(from, to: to) }
    }

    /// Of a link to a folder only the link is removed.
    static func remove(_ url: URL) throws {
        try removeTree(url.nativePath)
    }

    /// With 1 wait for all the files held open. Ignores errors.
    static func remove(_ urls: [URL]) {
        var left = urls
        try? retrying {
            var refusal: Error?
            left = left.filter { url in
                do { try removeTree(url.nativePath, waiting: false) } catch {
                    guard Win32FileFailure.isTransient(error) else { return false }
                    refusal = error
                    return true
                }
                return false
            }
            if let refusal { throw refusal }
        }
    }

    private static func retrying<T>(_ waiting: Bool = true, _ body: () throws -> T) throws -> T {
        waiting ? try FileRetry.attempt(isTransient: Win32FileFailure.isTransient, body) : try body()
    }

    private static func move(_ operation: String, _ from: String, to: String, flags: DWORD) throws {
        let moved = from.withCString(encodedAs: UTF16.self) { wideFrom in
            to.withCString(encodedAs: UTF16.self) { wideTo in MoveFileExW(wideFrom, wideTo, flags) }
        }
        guard moved else { throw Win32FileFailure(operation, to) }
    }

    private static func copyFile(_ from: String, to: String) throws {
        let copied = from.withCString(encodedAs: UTF16.self) { wideFrom in
            to.withCString(encodedAs: UTF16.self) { wideTo in CopyFileW(wideFrom, wideTo, true) }
        }
        guard copied else { throw Win32FileFailure("copy", to) }
    }

    /// On a failure the partial copy is removed.
    private static func copyTree(_ from: String, to: String) throws {
        let made = to.withCString(encodedAs: UTF16.self) { CreateDirectoryW($0, nil) }
        guard made else { throw Win32FileFailure("copy", to) }
        do {
            for entry in try Win32FolderEntry.all(in: from) {
                let landing = to + "\\" + entry.name
                if entry.isDirectory && !entry.isLink {
                    try copyTree(entry.path, to: landing)
                } else {
                    try copyFile(entry.path, to: landing)
                }
            }
        } catch {
            try? removeTree(to)
            throw error
        }
    }

    private static func removeTree(_ path: String, waiting: Bool = true) throws {
        guard let attributes = Win32Path.attributes(of: path) else { throw Win32FileFailure("remove", path) }
        let isDirectory = attributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0
        let isLink = attributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
        if isDirectory && !isLink {
            for entry in try retrying(waiting, { try Win32FolderEntry.all(in: path) }) {
                try removeTree(entry.path, waiting: waiting)
            }
        }
        if attributes & DWORD(FILE_ATTRIBUTE_READONLY) != 0 { Win32Path.clearReadOnly(path) }
        try retrying(waiting) {
            let removed = path.withCString(encodedAs: UTF16.self) {
                isDirectory ? RemoveDirectoryW($0) : DeleteFileW($0)
            }
            guard removed else { throw Win32FileFailure("remove", path) }
        }
    }
}
#endif
