import XCTest

@testable import kmap

final class StyleRecoveryTests: ImgFixtureTestCase {
    func testAMapThatReadsAsEmptyIsRefused() async throws {
        do {
            _ = try await recovery(points: [], log: Log()).run()
            XCTFail("a style of nothing")
        } catch RecoveryTrouble.noElements {}
    }

    /// It is not one without a TYP.
    func testWhyTheTypCannotBeReadIsLogged() async throws {
        let log = Log()
        let cut = ("MAPSTYLE", "TYP", Array(CompiledTyp.bytes.prefix(0x13B)))
        let report = try await recovery(points: [FixturePoint(type: 0x2e)], others: [cut], log: log).run()
        XCTAssertTrue(report.style.isEmpty)
        let warnings = log.snapshot().filter { $0.severity == .warn }.map(\.text)
        XCTAssertTrue(warnings.contains { $0.hasSuffix(TypReadError.truncated.localizedDescription) }, "\(warnings)")
    }

    private func recovery(
        points: [FixturePoint],
        others: [(name: String, ext: String, body: [UInt8])] = [],
        log: Log
    ) throws -> StyleRecovery {
        let bounds = BBox(minLon: 10, minLat: 50, maxLon: 13, maxLat: 51)
        let extract = directory.appendingPathComponent("r.osm.pbf")
        let writer = try PBFWriter(to: extract)
        writer.header(bbox: bounds)
        writer.nodes([PBFNode(id: 1, lat: 50.5, lon: 10.5, tags: [("shop", "toys")])])
        try writer.finish()
        let detail = [FixtureSubdivision(lon: 10.5, lat: 50.5, halfLon: 0.2, halfLat: 0.2, points: points)]
        let tile: [(name: String, ext: String, body: [UInt8])] = [
            ("63000001", "TRE", TreFixture.tre(bounds: bounds, detail: detail)),
            ("63000001", "RGN", TreFixture.rgn(detail: detail))
        ]
        let img = try ImgFixture.container(tile + others, into: directory)
        var recovery = StyleRecovery(img: img, extracts: [extract], log: log)
        recovery.anyGround = true
        return recovery
    }
}
