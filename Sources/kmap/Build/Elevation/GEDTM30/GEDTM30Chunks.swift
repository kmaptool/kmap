import Foundation

/// Tiles fetched and not yet converted. The name is the place in the file, which differs by
/// edition.
struct GEDTM30Chunks {
    private static let suffix = ".deflate"
    /// How long a chunk waits for its build to be run again.
    private static let longestWait: TimeInterval = 7 * 86400

    var directory: URL { Paths.cache.appendingPathComponent("gedtm-tiles", isDirectory: true) }

    /// `<offset>-<count>.deflate`, or a part of its download.
    static func isName(_ name: String) -> Bool {
        guard let dot = name.firstIndex(of: "."), name[dot...].hasPrefix(suffix) else { return false }
        let span = name[..<dot].split(separator: "-", omittingEmptySubsequences: false)
        guard span.count == 2, span.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else {
            return false
        }
        return PartFiles.isDownloadTail(name[dot...].dropFirst(suffix.count))
    }

    func file(_ span: GEDTM30Span) -> URL {
        directory.appendingPathComponent("\(span.offset)-\(span.count)\(Self.suffix)")
    }

    /// Whether nothing of it is left to download. A file cut short does not count.
    func has(_ span: GEDTM30Span) -> Bool { FileTools.size(of: file(span)) == span.count }

    /// Not while another kmap converts from them.
    /// - Returns: the bytes freed.
    func dropStale() -> Int64 {
        Folders.ensure(Paths.locks)
        guard let lock = HeldLock(trying: DownloadLock.file(for: directory)), lock.isHeld else { return 0 }
        defer { withExtendedLifetime(lock) {} }
        var freed: Int64 = 0
        let old = Date().addingTimeInterval(-Self.longestWait)
        for file in FolderListing.contents(of: directory) where Self.isName(file.lastPathComponent) {
            guard FileTools.isRegularFile(file), let modified = FileTools.modified(of: file), modified < old else {
                continue
            }
            freed += FileTools.size(of: file)
            FileTools.removeIfPresent(file)
        }
        return freed
    }
}
