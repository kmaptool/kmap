import Foundation

extension URL {
    /// Symlinks are resolved first. The paths are compared: a URL keeps a slash at the end.
    /// The number of the file tells 2 spellings apart from 2 files where the disk ignores case, as a
    /// Windows disk under Linux does.
    func sameFile(as other: URL) -> Bool {
        if pastLinks.path == other.pastLinks.path { return true }
        #if os(Windows)
        return false
        #else
        var one = stat(), two = stat()
        guard stat(path, &one) == 0, stat(other.path, &two) == 0 else { return false }
        return one.st_dev == two.st_dev && one.st_ino == two.st_ino
        #endif
    }

    /// For a missing file only the folder is resolved.
    private var pastLinks: URL {
        guard !FileTools.exists(self) else { return FileTools.resolvingLinks(self).standardizedFileURL }
        let path = standardizedFileURL
        return FileTools.resolvingLinks(path.deletingLastPathComponent())
            .appendingPathComponent(path.lastPathComponent).standardizedFileURL
    }
}
