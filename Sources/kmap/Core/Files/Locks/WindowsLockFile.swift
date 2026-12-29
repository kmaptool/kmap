#if os(Windows)
import Foundation
import WinSDK

/// An open lock file, locked by `LockFileEx` on the first byte.
struct LockFile {
    private static let attempts = 9
    /// Files refused for all the tries once, for their rights and not for a moment.
    private static let refused = Locked<Set<String>>([])

    private let handle: HANDLE

    /// A file that is being deleted does not open for a moment, and is tried again.
    /// - Throws: `LockFileClosed`.
    init(_ url: URL) throws {
        let path = url.nativePath
        let most = Self.refused.withLock { $0.contains(path) } ? 1 : Self.attempts
        for attempt in 1... {
            // The file of another user opens only for reading, which is enough for a lock.
            var (handle, code) = Self.open(path, DWORD(GENERIC_READ) | DWORD(GENERIC_WRITE))
            if handle == nil, code == DWORD(ERROR_ACCESS_DENIED) {
                (handle, code) = Self.open(path, DWORD(GENERIC_READ))
            }
            if let handle {
                self.handle = handle
                if most == 1 { Self.refused.withLock { _ = $0.remove(path) } }
                return
            }
            let isRefused = code == DWORD(ERROR_ACCESS_DENIED)
            guard attempt < most, isRefused || code == DWORD(ERROR_SHARING_VIOLATION) else {
                if isRefused { Self.refused.withLock { _ = $0.insert(path) } }
                throw LockFileClosed(isRefused: isRefused)
            }
            Sleep(25)
        }
        fatalError("unreachable")
    }

    /// The same for every path of the file.
    var identity: String? {
        var held = BY_HANDLE_FILE_INFORMATION()
        guard GetFileInformationByHandle(handle, &held) else { return nil }
        return "\(held.dwVolumeSerialNumber)-\(held.nFileIndexHigh)-\(held.nFileIndexLow)"
    }

    /// An open file cannot be removed.
    var isRemoved: Bool { false }

    func tryLock(shared: Bool) -> LockAttempt {
        if lock((shared ? 0 : DWORD(LOCKFILE_EXCLUSIVE_LOCK)) | DWORD(LOCKFILE_FAIL_IMMEDIATELY)) { return .locked }
        return GetLastError() == DWORD(ERROR_LOCK_VIOLATION) ? .busy : .failed
    }

    func waitForLock() { _ = lock(DWORD(LOCKFILE_EXCLUSIVE_LOCK)) }

    func touch() {
        var now = FILETIME()
        GetSystemTimeAsFileTime(&now)
        SetFileTime(handle, nil, nil, &now)
    }

    func close() {
        var overlapped = OVERLAPPED()
        UnlockFileEx(handle, 0, 1, 0, &overlapped)
        CloseHandle(handle)
    }

    /// Shared, so that another process waits for the lock and not for the file.
    private static func open(_ path: String, _ access: DWORD) -> (HANDLE?, DWORD) {
        path.withCString(encodedAs: UTF16.self) {
            let handle = CreateFileW(
                $0,
                access,
                DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE),
                nil,
                DWORD(OPEN_ALWAYS),
                DWORD(FILE_ATTRIBUTE_NORMAL),
                nil
            )
            return handle == INVALID_HANDLE_VALUE ? (nil, GetLastError()) : (handle, 0)
        }
    }

    private func lock(_ flags: DWORD) -> Bool {
        var overlapped = OVERLAPPED()
        return LockFileEx(handle, flags, 0, 1, 0, &overlapped)
    }
}
#endif
