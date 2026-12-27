import XCTest

@testable import kmap

final class StyleRecoveryTests: ImgFixtureTestCase {
    func testAMapThatReadsAsEmptyIsRefused() async throws {
        let extract = directory.appendingPathComponent("r.osm.pbf")
        let writer = try PBFWriter(to: extract)
        writer.header(bbox: BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51))
        writer.nodes([PBFNode(id: 1, lat: 50.5, lon: 10.5, tags: [("shop", "toys")])])
        try writer.finish()
        let empty = [FixtureSubdivision(lon: 10.5, lat: 50.5, halfLon: 0.2, halfLat: 0.2, points: [])]
        let bounds = BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51)
        let img = try ImgFixture.container(
            [
                ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: empty)),
                ("63000001", "RGN", TreFixture.rgn(detail: empty))
            ],
            into: directory
        )
        var recovery = StyleRecovery(img: img, extracts: [extract], log: Log())
        recovery.anyGround = true
        do {
            _ = try await recovery.run()
            XCTFail("a style of nothing")
        } catch RecoveryTrouble.noElements {}
    }
}
