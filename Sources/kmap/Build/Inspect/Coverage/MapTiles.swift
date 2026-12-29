import Foundation

/// The tiles of a map, from their headers.
enum MapTiles {
    static func of(_ url: URL) -> [TileBox] { of(url, files: ImgContainer.directory(of: url)) }

    /// By name, without the overview.
    static func of(_ url: URL, files: [ImgSubFile]) -> [TileBox] {
        let tiles = files.filter { $0.ext.uppercased() == "TRE" }
            .compactMap { file -> TileBox? in
                // The first 2 bytes are the length of the header.
                guard let opening = ImgContainer.read(file, from: url, length: 2).map([UInt8].init), opening.count == 2
                else { return nil }
                let length = Int(opening[0]) | Int(opening[1]) << 8
                guard length >= TreHeader.leastBytes, let header = ImgContainer.read(file, from: url, length: length)
                else { return nil }
                return TreHeader.box([UInt8](header)).map { TileBox(name: file.name, box: $0) }
            }
        return withoutOverview(tiles).sorted { $0.name < $1.name }
    }

    /// The box of an overview is that of the whole map and would cover every gap.
    static func withoutOverview(_ tiles: [TileBox]) -> [TileBox] {
        guard tiles.count > 1 else { return tiles }
        func holdsAll(_ outer: TileBox) -> Bool {
            tiles.allSatisfy { other in
                var box = other.box
                // West of the outer box is past 180 deg for a box over the seam.
                if box.minLon < outer.box.minLon {
                    box.minLon += 360
                    box.maxLon += 360
                }
                return other.name == outer.name || outer.box.contains(box)
            }
        }
        let kept = tiles.filter { !holdsAll($0) }
        // Equal boxes, as of a single tile and its overview: none is left out.
        return kept.isEmpty ? tiles : kept
    }
}
