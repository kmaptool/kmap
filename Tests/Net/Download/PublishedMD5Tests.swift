import XCTest

@testable import kmap

/// The `.md5` file beside an extract.
final class PublishedMD5Tests: XCTestCase {
    #if !os(Windows)
    func testTheChecksumIsTheFirstWord() async throws {
        let sum = "9e107d9d372bb6826bd81d3542a419d6"
        for text in ["\(sum)  a.osm.pbf\n", "\(sum)\ta.osm.pbf", "\(sum)\r\n", sum.uppercased()] {
            let server = try LoopbackServer { .serving(Data(text.utf8), to: $0) }
            defer { server.stop() }
            let found = await PublishedMD5.fetch(server.url("/a.md5"))
            XCTAssertEqual(found, sum, text)
        }
    }
    #endif
}
