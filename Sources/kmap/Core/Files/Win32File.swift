#if os(Windows)
import Foundation
import WinSDK

/// Files by the Win32 API, with the error codes of the system. Any process may lock a file against
/// replacing, renaming and deleting, and scanners do so to a new file for a moment. So an atomic
/// write keeps 1 unshared handle to the rename, and a refused change is tried again.
enum Win32File {
    /// Bytes handed to one `WriteFile`; the call takes a 32-bit count.
    private static let writeChunk = 1 << 30

    // MARK: What passes

    /// Another process has the file for a moment: unshared, undeletable, locked in part or mapped.
    static func isTransient(_ code: DWORD) -> Bool {
        code == DWORD(ERROR_SHARING_VIOLATION) || code == DWORD(ERROR_ACCESS_DENIED)
            || code == DWORD(ERROR_LOCK_VIOLATION) || code == DWORD(ERROR_USER_MAPPED_FILE)
    }

    static func isTransient(_ error: Error) -> Bool {
        (error as? Win32FileFailure).map { isTransient($0.code) } ?? false
    }

    /// For an error of Foundation, which keeps the code of the system in the underlying error.
    static func foundationErrorIsTransient(_ error: Error) -> Bool {
        if isTransient(error) { return true }
        let underlying = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError
        if let code = underlying?.code, isTransient(DWORD(clamping: code)) { return true }
        let cocoa = (error as NSError).code
        return cocoa == CocoaError.fileWriteNoPermission.rawValue || cocoa == CocoaError.fileLocking.rawValue
    }

    // MARK: Writing

    /// Writes `data` beside `url` into a temporary file nobody else may open, then renames
    /// it over `url` on the same handle. The temporary file is deleted on any failure.
    /// - Parameter part: the temporary file, of any name otherwise.
    static func writeAtomically(_ data: Data, to url: URL, through part: URL? = nil) throws {
        let path = url.nativePath
        let temporary =
            part?.nativePath
            ?? url.deletingLastPathComponent().nativePath + "\\." + url.lastPathComponent
            + ".\(UUID().uuidString.prefix(8)).tmp"
        let handle = temporary.withCString(encodedAs: UTF16.self) {
            CreateFileW(
                $0,
                DWORD(GENERIC_WRITE) | DWORD(DELETE),
                0,
                nil,
                DWORD(CREATE_NEW),
                DWORD(FILE_ATTRIBUTE_NORMAL),
                nil
            )
        }
        guard let handle, handle != INVALID_HANDLE_VALUE else {
            throw Win32FileFailure(operation: "create", path: temporary, code: GetLastError())
        }
        var landed = false
        defer {
            if !landed { discard(handle) }
            CloseHandle(handle)
        }
        try writeAll(data, to: handle, path: temporary)
        try FileRetry.attempt(isTransient: isTransient) {
            try rename(handle, to: path)
        }
        landed = true
    }

    private static func writeAll(_ data: Data, to handle: HANDLE, path: String) throws {
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            guard let base = bytes.baseAddress else { return }
            var written = 0
            while written < bytes.count {
                let chunk = DWORD(min(writeChunk, bytes.count - written))
                var wrote: DWORD = 0
                guard WriteFile(handle, base.advanced(by: written), chunk, &wrote, nil), wrote > 0 else {
                    throw Win32FileFailure(operation: "write", path: path, code: GetLastError())
                }
                written += Int(wrote)
            }
        }
    }

    /// Replaces what is at `path`. POSIX semantics first, which replace even a file open for
    /// reading; the classic rename where the volume has none, as on an SD card.
    private static func rename(_ handle: HANDLE, to path: String) throws {
        let name = Array(path.utf16)
        let nameBytes = name.count * MemoryLayout<WCHAR>.size
        let size = MemoryLayout<FILE_RENAME_INFO>.size + nameBytes + MemoryLayout<WCHAR>.size
        try withUnsafeTemporaryAllocation(byteCount: size, alignment: MemoryLayout<FILE_RENAME_INFO>.alignment) {
            buffer in
            _ = buffer.initializeMemory(as: UInt8.self, repeating: 0)
            let info = buffer.baseAddress!.bindMemory(to: FILE_RENAME_INFO.self, capacity: 1)
            info.pointee.RootDirectory = nil
            info.pointee.FileNameLength = DWORD(nameBytes)
            let nameField = buffer.baseAddress!.advanced(by: MemoryLayout<FILE_RENAME_INFO>.offset(of: \.FileName)!)
            name.withUnsafeBytes { nameField.copyMemory(from: $0.baseAddress!, byteCount: nameBytes) }

            info.pointee.Flags = DWORD(FILE_RENAME_FLAG_POSIX_SEMANTICS) | DWORD(FILE_RENAME_FLAG_REPLACE_IF_EXISTS)
            if SetFileInformationByHandle(handle, FileRenameInfoEx, info, DWORD(size)) { return }
            var code = GetLastError()
            // A read-only destination refuses the replace; POSIX semantics would not.
            if code == DWORD(ERROR_ACCESS_DENIED), clearReadOnly(path) {
                if SetFileInformationByHandle(handle, FileRenameInfoEx, info, DWORD(size)) { return }
                code = GetLastError()
            }
            guard
                code == DWORD(ERROR_NOT_SUPPORTED) || code == DWORD(ERROR_INVALID_PARAMETER)
                    || code == DWORD(ERROR_FILE_SYSTEM_LIMITATION)
            else {
                throw Win32FileFailure(operation: "replace", path: path, code: code)
            }
            info.pointee.Flags = 0
            info.pointee.ReplaceIfExists = 1
            guard SetFileInformationByHandle(handle, FileRenameInfo, info, DWORD(size)) else {
                throw Win32FileFailure(operation: "replace", path: path, code: GetLastError())
            }
        }
    }

    /// Clears the read-only attribute; false where there was none to clear.
    private static func clearReadOnly(_ path: String) -> Bool {
        path.withCString(encodedAs: UTF16.self) { wide in
            let attributes = GetFileAttributesW(wide)
            guard attributes != INVALID_FILE_ATTRIBUTES, attributes & DWORD(FILE_ATTRIBUTE_READONLY) != 0 else {
                return false
            }
            return SetFileAttributesW(wide, attributes & ~DWORD(FILE_ATTRIBUTE_READONLY))
        }
    }

    /// Marks the open file for deletion when the handle closes.
    private static func discard(_ handle: HANDLE) {
        var disposition = FILE_DISPOSITION_INFO(DeleteFileA: 1)
        _ = SetFileInformationByHandle(
            handle,
            FileDispositionInfo,
            &disposition,
            DWORD(MemoryLayout<FILE_DISPOSITION_INFO>.size)
        )
    }

    // MARK: Where a path leads

    /// The path the system reaches `path` by, past links, `subst` and mapped drives: a
    /// network folder reads as its server and share. Nil where it will not open.
    static func finalPath(of path: String) -> String? {
        let handle = path.withCString(encodedAs: UTF16.self) {
            CreateFileW(
                $0,
                0,
                DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE) | DWORD(FILE_SHARE_DELETE),
                nil,
                DWORD(OPEN_EXISTING),
                DWORD(FILE_FLAG_BACKUP_SEMANTICS),
                nil
            )
        }
        guard let handle, handle != INVALID_HANDLE_VALUE else { return nil }
        defer { CloseHandle(handle) }
        var buffer = [WCHAR](repeating: 0, count: 32_768)
        let length = GetFinalPathNameByHandleW(handle, &buffer, DWORD(buffer.count), DWORD(VOLUME_NAME_DOS))
        guard length > 0, Int(length) < buffer.count else { return nil }
        return String(decoding: buffer[0..<Int(length)], as: UTF16.self)
    }

    // MARK: Moving

    /// As `FileManager.moveItem`: fails where the destination exists. `MoveFileExW` copies a file
    /// to another volume but refuses a directory with ERROR_ACCESS_DENIED, so a directory is copied
    /// and removed here.
    static func move(_ source: URL, to destination: URL) throws {
        let from = source.nativePath
        let to = destination.nativePath
        if isDirectory(from), volume(of: from) != volume(of: destination.deletingLastPathComponent().nativePath) {
            try copyTree(from, to: to)
            // The copy is the move. What remains of the source is left, not copied again.
            try? removeTree(from)
            return
        }
        try FileRetry.attempt(isTransient: isTransient) {
            let moved = from.withCString(encodedAs: UTF16.self) { wideFrom in
                to.withCString(encodedAs: UTF16.self) { wideTo in
                    MoveFileExW(wideFrom, wideTo, DWORD(MOVEFILE_COPY_ALLOWED))
                }
            }
            guard moved else { throw Win32FileFailure(operation: "move", path: to, code: GetLastError()) }
        }
    }

    /// Renames within one volume: no copy, so a directory bound elsewhere fails.
    /// - Parameter waiting: try again while another process holds it.
    static func rename(_ source: URL, to destination: URL, waiting: Bool = true) throws {
        let from = source.nativePath
        let to = destination.nativePath
        func rename() throws {
            let moved = from.withCString(encodedAs: UTF16.self) { wideFrom in
                to.withCString(encodedAs: UTF16.self) { wideTo in MoveFileExW(wideFrom, wideTo, 0) }
            }
            guard moved else { throw Win32FileFailure(operation: "rename", path: to, code: GetLastError()) }
        }
        if waiting { try FileRetry.attempt(isTransient: isTransient, rename) } else { try rename() }
    }

    private static func isDirectory(_ path: String) -> Bool {
        let attributes = path.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) }
        return attributes != INVALID_FILE_ATTRIBUTES && attributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0
    }

    /// The root of the volume of `path`, `X:\`, or nil where unknown.
    static func volume(of path: String) -> String? {
        var root = [WCHAR](repeating: 0, count: Int(MAX_PATH))
        let found = path.withCString(encodedAs: UTF16.self) { GetVolumePathNameW($0, &root, DWORD(root.count)) }
        guard found else { return nil }
        return root.withUnsafeBufferPointer { String(decodingCString: $0.baseAddress!, as: UTF16.self) }.lowercased()
    }

    /// Copies a file or a directory tree, failing where the destination exists. A file
    /// held by another process is tried again, as a move is; any other refusal is final.
    static func copy(_ source: URL, to destination: URL) throws {
        let from = source.nativePath
        let to = destination.nativePath
        if isDirectory(from) {
            try copyTree(from, to: to)
            return
        }
        try FileRetry.attempt(isTransient: isTransient) {
            let copied = from.withCString(encodedAs: UTF16.self) { wideFrom in
                to.withCString(encodedAs: UTF16.self) { wideTo in CopyFileW(wideFrom, wideTo, true) }
            }
            guard copied else { throw Win32FileFailure(operation: "copy", path: to, code: GetLastError()) }
        }
    }

    /// Copies a directory tree, failing where the destination exists. A failure midway
    /// takes the partial copy away again.
    private static func copyTree(_ from: String, to: String) throws {
        let made = to.withCString(encodedAs: UTF16.self) { CreateDirectoryW($0, nil) }
        guard made else { throw Win32FileFailure(operation: "copy", path: to, code: GetLastError()) }
        do {
            for entry in try entries(in: from) {
                let landing = to + "\\" + entry.name
                if entry.isDirectory && !entry.isLink {
                    try copyTree(entry.path, to: landing)
                    continue
                }
                let copied = entry.path.withCString(encodedAs: UTF16.self) { wideFrom in
                    landing.withCString(encodedAs: UTF16.self) { wideTo in CopyFileW(wideFrom, wideTo, true) }
                }
                guard copied else { throw Win32FileFailure(operation: "copy", path: landing, code: GetLastError()) }
            }
        } catch {
            try? removeTree(to)
            throw error
        }
    }

    // MARK: Removing

    /// Removes a file, or a directory and everything in it. A link to a directory is
    /// removed as a link; what it points to is left alone.
    static func remove(_ url: URL) throws {
        try removeTree(url.nativePath)
    }

    /// With 1 wait for all of those held open, not 1 each.
    static func remove(_ urls: [URL]) {
        var left = urls
        try? FileRetry.attempt(isTransient: isTransient) {
            var refusal: Error?
            left = left.filter { url in
                do { try removeTree(url.nativePath, waiting: false) } catch {
                    guard isTransient(error) else { return false }
                    refusal = error
                    return true
                }
                return false
            }
            if let refusal { throw refusal }
        }
    }

    private static func removeTree(_ path: String, waiting: Bool = true) throws {
        let attributes = path.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) }
        guard attributes != INVALID_FILE_ATTRIBUTES else {
            throw Win32FileFailure(operation: "remove", path: path, code: GetLastError())
        }
        let isDirectory = attributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0
        let isLink = attributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
        if isDirectory && !isLink {
            func list() throws -> [Entry] { try entries(in: path) }
            let inside = waiting ? try FileRetry.attempt(isTransient: isTransient, list) : try list()
            for entry in inside { try removeTree(entry.path, waiting: waiting) }
        }
        if attributes & DWORD(FILE_ATTRIBUTE_READONLY) != 0 { _ = clearReadOnly(path) }
        func remove() throws {
            let removed = path.withCString(encodedAs: UTF16.self) {
                isDirectory ? RemoveDirectoryW($0) : DeleteFileW($0)
            }
            guard removed else { throw Win32FileFailure(operation: "remove", path: path, code: GetLastError()) }
        }
        if waiting { try FileRetry.attempt(isTransient: isTransient, remove) } else { try remove() }
    }

    // MARK: Walking

    private struct Entry {
        let name: String
        let path: String
        let isDirectory: Bool
        let isLink: Bool
    }

    /// Everything directly inside a directory.
    private static func entries(in directory: String) throws -> [Entry] {
        var found = WIN32_FIND_DATAW()
        let search = (directory + "\\*").withCString(encodedAs: UTF16.self) { FindFirstFileW($0, &found) }
        guard let search, search != INVALID_HANDLE_VALUE else {
            throw Win32FileFailure(operation: "list", path: directory, code: GetLastError())
        }
        defer { FindClose(search) }
        var out: [Entry] = []
        repeat {
            let name = withUnsafePointer(to: &found.cFileName) {
                $0.withMemoryRebound(to: WCHAR.self, capacity: Int(MAX_PATH)) {
                    String(decodingCString: $0, as: UTF16.self)
                }
            }
            guard name != "." && name != ".." else { continue }
            out.append(
                Entry(
                    name: name,
                    path: directory + "\\" + name,
                    isDirectory: found.dwFileAttributes & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0,
                    isLink: found.dwFileAttributes & DWORD(FILE_ATTRIBUTE_REPARSE_POINT) != 0
                )
            )
        } while FindNextFileW(search, &found)
        let end = GetLastError()
        guard end == DWORD(ERROR_NO_MORE_FILES) else {
            throw Win32FileFailure(operation: "list", path: directory, code: end)
        }
        return out
    }
}
#endif
