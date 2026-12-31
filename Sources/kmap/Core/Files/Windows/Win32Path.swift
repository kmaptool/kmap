#if os(Windows)
import Foundation
import WinSDK

enum Win32Path {
    /// Nil where there is nothing. Links are not followed.
    static func attributes(of path: String) -> DWORD? {
        let found = path.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) }
        return found == INVALID_FILE_ATTRIBUTES ? nil : found
    }

    static func isDirectory(_ path: String) -> Bool {
        attributes(of: path).map { $0 & DWORD(FILE_ATTRIBUTE_DIRECTORY) != 0 } ?? false
    }

    /// False where the path was not read-only.
    @discardableResult
    static func clearReadOnly(_ path: String) -> Bool {
        guard let attributes = attributes(of: path), attributes & DWORD(FILE_ATTRIBUTE_READONLY) != 0 else {
            return false
        }
        return path.withCString(encodedAs: UTF16.self) {
            SetFileAttributesW($0, attributes & ~DWORD(FILE_ATTRIBUTE_READONLY))
        }
    }

    /// Past links, `subst` and mapped drives: a network folder as its server and share. Nil where
    /// the path does not open.
    static func final(of path: String) -> String? {
        var last: String?
        while let handle = open(path) {
            defer { CloseHandle(handle) }
            let final = final(of: handle)
            // The file was replaced meanwhile: NTFS moves an open deleted file into a system
            // folder. The same path again is of a disk without link counts.
            var held = BY_HANDLE_FILE_INFORMATION()
            guard GetFileInformationByHandle(handle, &held), held.nNumberOfLinks == 0, final != last else {
                return final
            }
            last = final
        }
        return nil
    }

    /// The root of its volume, as `x:\`. Nil where unknown.
    static func volume(of path: String) -> String? {
        var root = [WCHAR](repeating: 0, count: Int(MAX_PATH))
        let found = path.withCString(encodedAs: UTF16.self) { GetVolumePathNameW($0, &root, DWORD(root.count)) }
        guard found else { return nil }
        return root.withUnsafeBufferPointer { String(decodingCString: $0.baseAddress!, as: UTF16.self) }.lowercased()
    }

    private static func open(_ path: String) -> HANDLE? {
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
        return handle == INVALID_HANDLE_VALUE ? nil : handle
    }

    private static func final(of handle: HANDLE) -> String? {
        var buffer = [WCHAR](repeating: 0, count: 32_768)
        let length = GetFinalPathNameByHandleW(handle, &buffer, DWORD(buffer.count), DWORD(VOLUME_NAME_DOS))
        guard length > 0, Int(length) < buffer.count else { return nil }
        return String(decoding: buffer[0..<Int(length)], as: UTF16.self)
    }
}
#endif
