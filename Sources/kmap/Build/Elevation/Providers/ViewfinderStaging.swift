import Foundation

/// What a fetch leaves in the folder of a source while it runs: an archive and the folder it is
/// unpacked into, each marked with 8 hexadecimal digits.
enum ViewfinderStaging {
    private static let archive = "download-", unpacked = "unpack-", zip = ".zip"
    private static let markLength = 8
    /// A younger one may be of another kmap.
    private static let abandonedAfter: TimeInterval = 3600

    static func archive(in directory: URL) -> URL {
        directory.appendingPathComponent(archive + mark() + zip)
    }

    static func unpackFolder(in directory: URL) -> URL {
        directory.appendingPathComponent(unpacked + mark())
    }

    /// Removes what a killed fetch left.
    /// - Parameter entries: of the folder.
    static func removeAbandoned(among entries: [URL], in directory: URL, now: Date = Date()) {
        // The parts of a download go together: some are complete long before the others.
        let own = entries.filter { isOwn($0, in: directory) }
        let fetches = Dictionary(grouping: own) { stem($0.lastPathComponent) }
        for entries in fetches.values {
            guard let newest = entries.map({ FileTools.modified(of: $0) ?? now }).max(),
                now.timeIntervalSince(newest) > abandonedAfter
            else { continue }
            for entry in entries { FileTools.removeIfPresent(entry) }
        }
    }

    static func isOwn(_ entry: URL, in directory: URL) -> Bool {
        let name = entry.lastPathComponent
        guard isOwnName(name) else { return false }
        return isUnpackFolder(name) ? FileTools.isPlainFolder(entry, in: directory) : FileTools.isRegularFile(entry)
    }

    static func isOwnName(_ name: String) -> Bool {
        isUnpackFolder(name) || archiveTail(name).map(PartFiles.isDownloadTail) ?? false
    }

    static func isUnpackFolder(_ name: String) -> Bool {
        name.hasPrefix(unpacked) && isMark(name.dropFirst(unpacked.count))
    }

    /// The archive of a part, or the name itself.
    private static func stem(_ name: String) -> String {
        archiveTail(name).map { String(name.dropLast($0.count)) } ?? name
    }

    /// What follows the name of an archive; nil for any other name.
    private static func archiveTail(_ name: String) -> Substring? {
        guard name.hasPrefix(archive) else { return nil }
        let marked = name.dropFirst(archive.count)
        let rest = marked.dropFirst(markLength)
        guard isMark(marked.prefix(markLength)), rest.hasPrefix(zip) else { return nil }
        return rest.dropFirst(zip.count)
    }

    private static func mark() -> String {
        String(UUID().uuidString.prefix(markLength))
    }

    private static func isMark(_ text: Substring) -> Bool {
        text.count == markLength && text.allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}
