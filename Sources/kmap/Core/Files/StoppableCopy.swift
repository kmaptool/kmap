import Foundation

/// A copy of a file or a folder that takes a while.
enum StoppableCopy {
    private static let block = 8 << 20

    /// A folder removed meanwhile is not made again.
    /// - Throws: `CancellationError` where `shouldStop` returns true.
    static func copy(_ source: URL, to destination: URL, shouldStop: () -> Bool) throws {
        guard !FileTools.isDirectory(source) else {
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
            for entry in try FolderListing.entries(of: source) {
                let place = destination.appendingPathComponent(entry.lastPathComponent)
                try copy(entry, to: place, shouldStop: shouldStop)
            }
            return
        }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileTools.openForWriting(destination, appending: false)
        defer { try? output.close() }
        while try Pool.drained({
            if shouldStop() { throw CancellationError() }
            guard let data = try input.read(upToCount: block), !data.isEmpty else { return false }
            try FileTools.naming(destination) { try output.write(contentsOf: data) }
            return true
        }) {}
        try FileTools.naming(destination) { try output.close() }
    }
}
