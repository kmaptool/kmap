import Foundation

/// The copy of the index on the disk.
enum RegionIndexCache {
    /// An older one is downloaded again.
    private static let longestAge: TimeInterval = 7 * .day

    /// The content of any age. Nil where there is none.
    static func content() -> Data? { try? Data(contentsOf: Paths.indexCache) }

    static func freshContent() -> Data? { isFresh(Paths.indexCache) ? content() : nil }

    /// Of any age. Nil also for a damaged one.
    static func tree() -> RegionTree? { content().flatMap { try? RegionIndexReader.tree(from: $0) } }

    static func keep(_ content: Data) { try? FileTools.write(content, to: Paths.indexCache) }

    /// By its date. One in the future does not count.
    static func isFresh(_ file: URL, now: Date = Date()) -> Bool {
        FileTools.modified(of: file).map { (0..<longestAge).contains(now.timeIntervalSince($0)) } ?? false
    }
}
