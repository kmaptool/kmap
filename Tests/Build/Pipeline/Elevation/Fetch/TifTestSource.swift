#if !os(Windows)
import XCTest

@testable import kmap

struct TifTestSource: DEMTileSource {
    let server: LoopbackServer
    let sourceID = "test1", directoryName = "TEST1", grid = HGTGrid.oneArcSecond, label = "Test", family = "Test"
    let tifCacheName = "test-tif-\(UUID().uuidString.prefix(8))", tileListCacheName = "test.txt"
    let tileListURL: URL? = nil, longitudeSteps = LongitudeSteps.copernicus

    func tileURL(_ cell: DegreeCell) -> URL? { server.url("/\(cell.name).tif") }
    func isWholeTileList(_ data: Data) -> Bool { true }

    func parseTileList(_ text: String) -> Set<DegreeCell> { [] }
}
#endif
