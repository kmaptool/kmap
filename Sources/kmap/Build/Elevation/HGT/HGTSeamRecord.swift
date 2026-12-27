import Foundation

/// The tiles of a folder known to agree with those around them, so that a build reads only the
/// edges that may have changed. A tile is known while it and the 8 around it have their dates.
struct HGTSeamRecord {
    static let fileName = "seams.txt"
    /// A new version of the rules for edges needs a new number.
    private static let header = "# kmap seams, VERSION=1"
    /// The longest tick there is, in seconds: FAT keeps even seconds, rounded either way.
    private static let tick = 3.0

    let directory: URL
    /// By the name of the cell.
    private var known: [String: String]
    private var dates: [DegreeCell: Date?] = [:]

    init(in directory: URL) {
        self.directory = directory
        known = Self.read(directory.appendingPathComponent(Self.fileName))
    }

    /// - Returns: what `add` needs, by the cells whose edges are to be looked at.
    mutating func unknown(_ cells: [DegreeCell]) -> [DegreeCell: HGTSeamState] {
        cells.reduce(into: [:]) { unknown, cell in
            guard date(of: cell) != nil else { return }
            let state = state(of: cell)
            if known[cell.name] != state.dates { unknown[cell] = state }
        }
    }

    /// Under the lock of the folder, as another kmap may add its own. A folder that cannot be
    /// written has no record.
    /// - Parameter settled: with their states from before their edges were read.
    func add(_ settled: [DegreeCell: HGTSeamState]) {
        let file = directory.appendingPathComponent(Self.fileName)
        var all = Self.read(file)
        for (cell, state) in settled where state.showsChanges { all[cell.name] = state.dates }
        let lines = all.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)\n" }
        let text = Data((Self.header + "\n" + lines.joined()).utf8)
        try? FileTools.write(text, to: file, through: ElevationPart(of: file).url)
    }

    private static func read(_ file: URL) -> [String: String] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        let lines = text.split(separator: "\n")
        guard let first = lines.first, first == header else { return [:] }
        return lines.dropFirst().reduce(into: [:]) { known, line in
            let words = line.split(separator: " ")
            if words.count == 2 { known[String(words[0])] = String(words[1]) }
        }
    }

    /// Of the tile and of those around it.
    private mutating func state(of cell: DegreeCell) -> HGTSeamState {
        let now = Date()
        var all: [Date?] = []
        for north in -1...1 { for east in -1...1 { all.append(date(of: cell.offset(north: north, east: east))) } }
        let text = all.map { $0.map { String($0.timeIntervalSinceReferenceDate.bitPattern, radix: 16) } ?? "" }
        return HGTSeamState(
            dates: MD5.hex(of: Array(text.joined(separator: " ").utf8)),
            // A date ahead of the clock shows them too: the next write has another one.
            showsChanges: all.allSatisfy { $0.map { abs(now.timeIntervalSince($0)) > Self.tick } ?? true }
        )
    }

    /// Nil without a tile.
    private mutating func date(of cell: DegreeCell) -> Date? {
        if let date = dates[cell] { return date }
        let date = FileTools.modified(of: directory.appendingPathComponent(cell.tileName))
        dates[cell] = .some(date)
        return date
    }
}
