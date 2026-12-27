import Foundation

struct ImgElements {
    let img: URL
    let grounds: [ImgGround]
    /// Extended polygons and points (0x10000 and up); extended lines are always read.
    let extendedAreasAndPoints: Bool
    var coarserLevels = false
    /// Only the subdivisions drawn at this resolution, whatever their level: for comparing maps
    /// that ladder their zooms differently.
    var resolution: Int? = nil

    /// Hands every element to `emit`, in file order. `tile` is called before each tile is read,
    /// where cancellation is checked.
    func read(
        tick: () throws -> Void,
        tile: () throws -> Void = {},
        emit: (ElementKind, Int, [ImgCoord]) -> Void
    ) throws {
        try read(tick: tick, tile: tile) { kind, type, coords, _ in emit(kind, type, coords) }
    }

    func read(
        tick: () throws -> Void,
        tile: () throws -> Void = {},
        emit: (ElementKind, Int, [ImgCoord], Int) -> Void
    ) throws {
        let directory = ImgContainer.directory(of: img)
        let tiles = directory.filter { $0.ext.uppercased() == "TRE" }
        guard !tiles.isEmpty else { throw ImgReadError.noTiles }
        // A map read in part would pass for a smaller one.
        guard ImgContainer.isWhole(img, headers: false) else { throw ImgReadError.cutShort }
        for tre in tiles {
            guard
                let rgn = directory.first(where: {
                    $0.name == tre.name && $0.ext.uppercased() == "RGN"
                })
            else { throw ImgReadError.malformed(tre.name, "no RGN beside the TRE") }
            try tile()
            guard let treData = ImgContainer.read(tre, from: img) else {
                throw ImgReadError.malformed(tre.name, "the TRE cannot be read")
            }
            let tree = try SubdivisionTree(treData, tile: tre.name)
            // Level 0 is the detail level by number, not position.
            let divisions = tree.subdivisions.compactMap {
                division -> (ImgSubdivision, whole: Bool, asked: [ImgGround])? in
                guard
                    resolution.map({ 24 - division.shift == $0 })
                        ?? (coarserLevels ? division.level > 0 : division.level == 0),
                    grounds.contains(where: { division.near($0) })
                else { return nil }
                let reach = division.reach(on: grounds)
                return reach.whole || !reach.asked.isEmpty ? (division, reach.whole, reach.asked) : nil
            }
            // Only tiles near the ground are read: a device map is gigabytes, often on a card.
            guard !divisions.isEmpty else { continue }
            guard let rgnData = ImgContainer.read(rgn, from: img) else {
                throw ImgReadError.malformed(tre.name, "the RGN cannot be read")
            }
            let region = try RgnReader(rgnData, tile: tre.name)
            for (division, whole, asked) in divisions {
                try region.read(
                    division,
                    extendedAreasAndPoints: extendedAreasAndPoints,
                    tile: tre.name
                ) { kind, type, coords in
                    try tick()
                    guard whole || coords.contains(where: { c in asked.contains { $0.contains(c) } })
                    else { return }
                    emit(kind, type, ImgCoord.broughtRound(coords), 24 - division.shift)
                }
            }
        }
    }
}
