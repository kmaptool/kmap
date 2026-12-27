import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif os(Windows)
import WinSDK
import ucrt
#endif

/// An advisory lock between processes: `flock` on the Unixes, `LockFileEx` on Windows, on the first
/// byte of the file. The handle is owned here, so a throw releases the lock.
struct FileLock {
    /// Runs `body` with `file` locked against other kmap processes. Where the file cannot be
    /// opened, `body` runs unlocked.
    static func holding<T>(_ file: URL, _ body: () throws -> T) rethrows -> T {
        #if os(Windows)
        // Shared modes, so that a 2nd process waits for the lock and does not fail to open the
        // file.
        func opened(_ access: DWORD) -> HANDLE? {
            let handle = file.nativePath.withCString(encodedAs: UTF16.self) { path in
                CreateFileW(
                    path,
                    access,
                    DWORD(FILE_SHARE_READ) | DWORD(FILE_SHARE_WRITE),
                    nil,
                    DWORD(OPEN_ALWAYS),
                    DWORD(FILE_ATTRIBUTE_NORMAL),
                    nil
                )
            }
            return handle == INVALID_HANDLE_VALUE ? nil : handle
        }
        // Another user's lock file opens only to read, which is enough to lock.
        guard let handle = opened(DWORD(GENERIC_READ) | DWORD(GENERIC_WRITE)) ?? opened(DWORD(GENERIC_READ))
        else { return try body() }
        defer { CloseHandle(handle) }
        var overlapped = OVERLAPPED()
        let locked = LockFileEx(handle, DWORD(LOCKFILE_EXCLUSIVE_LOCK), 0, 1, 0, &overlapped)
        defer {
            if locked {
                var releasing = OVERLAPPED()
                UnlockFileEx(handle, 0, 1, 0, &releasing)
            }
        }
        return try body()
        #else
        // Not inherited by a tool the body starts.
        var descriptor = open(file.nativePath, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        // Another user's lock file opens only to read, which is enough to lock.
        if descriptor < 0, errno == EACCES { descriptor = open(file.nativePath, O_RDONLY | O_CLOEXEC) }
        guard descriptor >= 0 else { return try body() }
        defer {
            flock(descriptor, LOCK_UN)
            close(descriptor)
        }
        // A signal cuts a wait short, and the wait goes on.
        while flock(descriptor, LOCK_EX) != 0, errno == EINTR {}
        return try body()
        #endif
    }
}
