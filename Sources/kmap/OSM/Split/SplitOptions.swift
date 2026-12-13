import Foundation

struct SplitOptions {
    private static let mostMapID = 99_999_999

    var inputs: [URL]
    var outputDirectory: URL
    var mapID: Int
    var maxNodes: Int
    /// mkgmap compiles 1 tile per core.
    var leastTiles: Int = 1
    /// A smaller tile costs mkgmap more than it saves.
    var leastNodesPerTile: Int = 500_000
    var description: String
    /// Nil to compute them.
    var areas: [TileArea]?
    /// Stand in for a header box round every longitude.
    var outlines: [BBox] = []
    /// 0 on a stock mkgmap, which cannot paint past the frame.
    var shapeOverlap: Int32 = TileOverlap.shape

    /// `maxNodes` keeps a tile inside Garmin's 16 MB drawing section.
    func nodesPerTile(of total: Int) -> Int {
        guard leastTiles > 1 else { return maxNodes }
        return min(maxNodes, max(leastNodesPerTile, (total - 1) / leastTiles + 1))
    }

    func validate() throws {
        guard !inputs.isEmpty else { throw SplitTrouble.noInputs }
        guard inputs.count <= RingPlace.mostFiles else { throw SplitTrouble.tooManyInputs(inputs.count) }
        try check(tiles: 1)
        guard maxNodes > 0 else { throw SplitTrouble.noRoomForNodes }
        guard (0...MapUnits.grain).contains(shapeOverlap) else { throw SplitTrouble.overlapTooWide(shapeOverlap) }
        guard let areas else { return }
        guard !areas.isEmpty else { throw SplitTrouble.noAreas }
        try check(tiles: areas.count)
        for (index, area) in areas.enumerated() {
            guard area.minLat < area.maxLat, area.minLon < area.maxLon, area.isOnThePlanet else {
                throw SplitTrouble.noSuchGround(area: index + 1)
            }
        }
        for (index, area) in GridSnap.snapped(areas).enumerated()
        where area.minLat >= area.maxLat || area.minLon >= area.maxLon {
            throw SplitTrouble.tooThin(area: index + 1)
        }
    }

    /// A map has 8 digits for its number, and no tile may land on an extract.
    func check(tiles count: Int) throws {
        guard count <= AreaNames.mostAreas else {
            throw SplitTrouble.tooManyAreas(count, most: AreaNames.mostAreas)
        }
        guard mapID > 0, mapID <= Self.mostMapID - (count - 1) else { throw SplitTrouble.noNumbers(from: mapID) }
        for input in inputs where isTile(input, of: count) {
            throw SplitTrouble.tileOverInput(input.lastPathComponent)
        }
    }

    private func isTile(_ input: URL, of count: Int) -> Bool {
        let folder = FileTools.resolvingLinks(input).deletingLastPathComponent()
        return folder.sameFile(as: outputDirectory)
            && (mapID..<mapID + count).contains {
                outputDirectory.appendingPathComponent(SplitTile.fileName("\($0)")).sameFile(as: input)
            }
    }
}
