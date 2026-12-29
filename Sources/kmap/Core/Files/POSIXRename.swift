#if !os(Windows)
import Foundation

enum POSIXRename {
    /// Replaces a file at `destination`.
    static func replacing(_ source: URL, to destination: URL) throws {
        guard rename(source.path, destination.path) == 0 else { throw failure() }
    }

    /// Fails where `destination` is taken.
    static func toFreeName(_ source: URL, to destination: URL) throws {
        #if canImport(Darwin)
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) != 0 else { return }
        // exFAT has no such rename.
        guard errno == ENOTSUP else { throw failure() }
        #endif
        // glibc's renameat2 is not in Swift's headers. Another process may make `destination` after
        // the check.
        guard !FileTools.isTaken(destination) else { throw POSIXError(.EEXIST) }
        try replacing(source, to: destination)
    }

    private static func failure() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}
#endif
