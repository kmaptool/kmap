#if !os(Windows)
import XCTest

@testable import kmap

struct TifTestSource: DEMTileSource {
    let server: LoopbackServer
    let sourceID = "test1", directoryName = "TEST1", nodes = 3601, label = "Test", family = "Test"
    let tifCacheName = "test-tif-\(UUID().uuidString.prefix(8))", tileListCacheName = "test.txt"
    let tileListURL: URL? = nil

    func tileURL(lat: Int, lon: Int) -> URL? { server.url("/\(HGTName.of(lat: lat, lon: lon)).tif") }
    func parseTileList(_ text: String) -> Set<String> { [] }
}
#endif
