import Foundation

/// A file of the elevation cache still being written, beside its place: `N45E006.hgt.<hex>.part`.
struct ElevationPart {
    private static let ending = ".part"
    private static let markLength = 8
    private static let abandonedAfter: TimeInterval = 3600

    let url: URL

    init(of file: URL) {
        let mark = UUID().uuidString.prefix(Self.markLength)
        url = file.deletingLastPathComponent().appendingPathComponent("\(file.lastPathComponent).\(mark)\(Self.ending)")
    }

    /// The name of the file it is of. Nil for any other name.
    static func whole(_ name: String) -> String? {
        guard name.hasSuffix(ending) else { return nil }
        let marked = name.dropLast(ending.count), mark = marked.suffix(markLength), file = marked.dropLast(markLength)
        guard file.last == ".", mark.allSatisfy(\.isHexDigit), file.count > 1 else { return nil }
        return String(file.dropLast())
    }

    /// Those a killed kmap left. A younger one may be of another kmap.
    static func removeAbandoned(among entries: [URL], of kind: CacheFolderKind) {
        for entry in entries {
            let name = entry.lastPathComponent
            guard whole(name) != nil, CacheClearing.isOwn(name, in: kind), FileTools.isRegularFile(entry),
                let changed = FileTools.modified(of: entry), Date().timeIntervalSince(changed) > abandonedAfter
            else { continue }
            FileTools.removeIfPresent(entry)
        }
    }

    func write(_ tile: HGTTile) throws {
        try FileTools.fill(url, with: Data(tile.bytes))
        // mkgmap reads a short file as a wall of zeroes.
        let size = FileTools.size(of: url)
        guard size == tile.grid.bytes else { throw HGTCutShort(size: size, expected: tile.grid.bytes) }
    }
}
