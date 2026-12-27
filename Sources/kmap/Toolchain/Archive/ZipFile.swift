import Foundation

enum ZipFile {
    private static let opening = Data([0x50, 0x4B, 0x03, 0x04]), end = Data([0x50, 0x4B, 0x05, 0x06])
    /// The end record, and the comment that may follow it.
    private static let longestEnd = 22 + 65535

    /// Whether the file begins and ends as an archive does.
    static func isWhole(_ file: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? handle.close() }
        let size = max(0, FileTools.size(of: file))
        guard let head = try? handle.read(upToCount: opening.count), head == opening,
            (try? handle.seek(toOffset: UInt64(max(0, size - Int64(longestEnd))))) != nil,
            let tail = try? handle.readToEnd()
        else { return false }
        return tail.range(of: end, options: .backwards) != nil
    }
}
