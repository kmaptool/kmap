import Foundation

/// What the tiles of the coastline data have that lie over some cells.
struct CoastIndex {
    static let fileName = "index.txt.gz"

    private let grounds: [CoastTile: CoastGround]

    /// - Parameter text: lines such as `-1015808_1048576;sea`, for all the earth.
    init(_ text: [UInt8], over cells: some Sequence<DegreeCell>) {
        let wanted = Set(cells.flatMap(CoastTile.over))
        var grounds: [CoastTile: CoastGround] = [:]
        text.withUnsafeBytes { text in
            for line in text.split(whereSeparator: { $0 == UInt8(ascii: "\n") || $0 == UInt8(ascii: "\r") }) {
                guard let mark = line.firstIndex(of: UInt8(ascii: ";")),
                    let tile = CoastTile(corner: line[..<mark]), wanted.contains(tile)
                else { continue }
                grounds[tile] = CoastGround(String(decoding: line[(mark + 1)...], as: UTF8.self))
            }
        }
        self.grounds = grounds
    }

    /// The files with the shores of the cell. Nil where a tile of it is land, or is not known.
    func shores(of cell: DegreeCell) -> [String]? {
        var files: [String] = []
        for tile in CoastTile.over(cell) {
            switch grounds[tile] {
            case .sea: continue
            case .shore(let file): files.append(file)
            case .land, nil: return nil
            }
        }
        return files
    }
}
