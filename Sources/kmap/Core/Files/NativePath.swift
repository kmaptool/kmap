import Foundation

extension URL {
    /// The path as the system writes it, for child processes and for display. `path` on Windows is
    /// `E:/dir/file`.
    var nativePath: String {
        // Nil only for a URL that is not of a file.
        withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } ?? path }
    }
}
