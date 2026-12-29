#if os(Windows)
import Foundation
import WinSDK

/// Writes a file through a temporary one beside it, with 1 handle from the first byte to the
/// rename, so that no other process can open it.
enum Win32AtomicWrite {
    /// `WriteFile` takes a 32-bit count.
    private static let writeChunk = 1 << 30

    /// - Parameter part: the temporary file, nil for a generated name. Deleted on a failure.
    static func write(_ data: Data, to url: URL, through part: URL? = nil) throws {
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
        guard let handle, handle != INVALID_HANDLE_VALUE else { throw Win32FileFailure("create", temporary) }
        var landed = false
        defer {
            if !landed { discard(handle) }
            CloseHandle(handle)
        }
        try fill(handle, with: data, path: temporary)
        try FileRetry.attempt(isTransient: Win32FileFailure.isTransient) {
            try rename(handle, to: url.nativePath)
        }
        landed = true
    }

    private static func fill(_ handle: HANDLE, with data: Data, path: String) throws {
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            guard let base = bytes.baseAddress else { return }
            var written = 0
            while written < bytes.count {
                let chunk = DWORD(min(writeChunk, bytes.count - written))
                var wrote: DWORD = 0
                guard WriteFile(handle, base.advanced(by: written), chunk, &wrote, nil), wrote > 0 else {
                    throw Win32FileFailure("write", path)
                }
                written += Int(wrote)
            }
        }
    }

    /// Replaces what is at `path`. With POSIX semantics, which replace also a file open for
    /// reading, or without on a volume that has none, as an SD card.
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
            // The destination may be read-only.
            if code == DWORD(ERROR_ACCESS_DENIED), Win32Path.clearReadOnly(path) {
                if SetFileInformationByHandle(handle, FileRenameInfoEx, info, DWORD(size)) { return }
                code = GetLastError()
            }
            guard
                code == DWORD(ERROR_NOT_SUPPORTED) || code == DWORD(ERROR_INVALID_PARAMETER)
                    || code == DWORD(ERROR_FILE_SYSTEM_LIMITATION)
            else { throw Win32FileFailure("replace", path, code: code) }
            info.pointee.Flags = 0
            info.pointee.ReplaceIfExists = 1
            guard SetFileInformationByHandle(handle, FileRenameInfo, info, DWORD(size)) else {
                throw Win32FileFailure("replace", path)
            }
        }
    }

    /// The file is deleted when the handle closes.
    private static func discard(_ handle: HANDLE) {
        var disposition = FILE_DISPOSITION_INFO(DeleteFileA: 1)
        _ = SetFileInformationByHandle(
            handle,
            FileDispositionInfo,
            &disposition,
            DWORD(MemoryLayout<FILE_DISPOSITION_INFO>.size)
        )
    }
}
#endif
