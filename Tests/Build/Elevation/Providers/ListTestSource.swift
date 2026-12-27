import Foundation

@testable import kmap

/// A source whose list has a name on each line.
struct ListTestSource: DEMTileSource {
    let tileListURL: URL?
    let longitudeSteps = LongitudeSteps.even
    let sourceID = "list1", directoryName = "LIST1", grid = HGTGrid.oneArcSecond, label = "List", family = "List"
    let tifCacheName = "list-tif", tileListCacheName = "list-\(UUID().uuidString).txt"

    func tileURL(_ cell: DegreeCell) -> URL? { nil }

    func isWholeTileList(_ data: Data) -> Bool { data.last == UInt8(ascii: "\n") }

    func parseTileList(_ text: String) -> Set<DegreeCell> {
        Set(text.split(whereSeparator: \.isNewline).compactMap { DegreeCell(name: String($0)) })
    }
}
