import Foundation

enum SplitTrouble: Error, Equatable, CustomStringConvertible, LocalizedError {
    case noInputs
    case tooManyInputs(Int)
    case noRoomForNodes
    case noNumbers(from: Int)
    case tileOverInput(String)
    case overlapTooWide(Int32)
    case noAreas
    case noSuchGround(area: Int)
    case tooThin(area: Int)
    case empty
    case tooManyAreas(Int, most: Int)
    case tooManyTileSets

    var errorDescription: String? { description }

    var description: String {
        switch self {
        case .noInputs: "there is no extract to split"
        case .tooManyInputs(let n): "\(n) extracts are too many to split at once, the most is \(RingPlace.mostFiles)"
        case .noRoomForNodes: "a tile must hold at least 1 node"
        case .noNumbers(let first): "tiles numbered from \(first) do not all have a number of 1 to 8 digits"
        case .tileOverInput(let name):
            "a tile would overwrite the extract \(name) — name another folder or change --mapid"
        case .overlapTooWide(let units): "a tile overlap of \(units) units is not from 0 to \(MapUnits.grain)"
        case .noAreas: "the list of areas is empty"
        case .noSuchGround(let n): "area \(n) is empty or beyond the planet"
        case .tooThin(let n): "area \(n) is too thin for the grid of \(MapUnits.grain) map units"
        case .empty: "the extract holds no nodes"
        case .tooManyAreas(let n, let most): "\(n) tiles are too many for a split, the most is \(most)"
        case .tooManyTileSets: "the tiles meet in more ways than a split can name; build the region in parts"
        }
    }
}
