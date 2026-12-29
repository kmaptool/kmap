import XCTest

@testable import kmap

final class UnclaimedSheetTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("unopened-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testARuleTakesThePictureOfItsNumber() throws {
        let sheet = try sheet(
            points: "cuisine=pizza\n    [0x2a0a resolution 24]",
            [picture(0x2a0a, 0x11002, .point)]
        )
        XCTAssertEqual(
            sheet,
            [
                "@@ points", "- cuisine=pizza", "-     [0x2a0a resolution 24]", "+ cuisine=pizza",
                "+     [0x11002 resolution 24]"
            ]
        )
    }

    func testARoadKeepsItsRoutingUnderThePicture() throws {
        let rule = "junction=roundabout & highway=primary [0x0c road_class=3 road_speed=1 resolution 19]"
        XCTAssertEqual(
            try sheet(lines: rule, [picture(0x0c, 0x10e04, .line)]),
            [
                "@@ lines", "- " + rule, "+ junction=roundabout & highway=primary [0x10e04 resolution 19 continue]",
                "+ " + rule
            ]
        )
    }

    func testARoadOverTwoLinesTakesThePictureOverTwoLines() throws {
        let condition = "junction=roundabout & highway=primary",
            type = "    [0x0c road_class=3 road_speed=1 resolution 19]"
        XCTAssertEqual(
            try sheet(lines: condition + "\n" + type, [picture(0x0c, 0x10e04, .line)]),
            [
                "@@ lines", "- " + condition, "- " + type, "+ " + condition,
                "+     [0x10e04 resolution 19 continue]", "+ " + condition, "+ " + type
            ]
        )
    }

    func testNothingIsWrittenWithoutAPictureOfItsOwn() throws {
        let rule = "junction=roundabout & highway=primary [0x10802 resolution 19]"
        XCTAssertEqual(try sheet(lines: rule, []), [])
        XCTAssertEqual(try sheet(lines: rule, [picture(0x10802, 0x10802, .line)]), [])
        XCTAssertEqual(try sheet(lines: rule, [picture(0x10802, 0x10e04, .polygon)]), [])
        XCTAssertEqual(try sheet(lines: rule, [picture(0x10802, 0x0c, .line)]), [], "a road of its own")
        XCTAssertEqual(try sheet(lines: rule, [picture(0x10802, 0x10e04, .line)], already: [rule]), [])
        XCTAssertFalse(try sheet(lines: rule, [picture(0x10802, 0x10e04, .line)]).isEmpty)
    }

    func testARuleThatGoesOnStays() throws {
        let rule = "junction=roundabout & highway=primary [0x10802 resolution 19 continue]"
        XCTAssertEqual(try sheet(lines: rule, [picture(0x10802, 0x10e04, .line)]), [])
    }

    func testARuleSeenTooLittleTakesThePictureButNotOneThatTheEvidenceTellsOf() throws {
        let rule = "natural=spring & drinking_water=yes [0x6515 resolution 24]"
        let ported = [picture(0x6515, 0x11007, .point)]
        XCTAssertEqual(
            try sheet(points: rule, ported),
            ["@@ points", "- " + rule, "+ natural=spring & drinking_water=yes [0x11007 resolution 24]"]
        )
        XCTAssertEqual(try sheet(points: rule, ported, witnessed: true), [])
        XCTAssertFalse(try sheet(points: rule, ported, witnessed: false).isEmpty, "seen with another number")
        XCTAssertEqual(try sheet(points: rule, ported, painted: [.point: [0x6515]]), [], "their own picture")
        XCTAssertEqual(try sheet(points: rule, ported, undrawn: .of([.point: [0x6515]])), [], "undrawn")
    }

    func testAnOpenedRoadIsLeftToItsSiblings() throws {
        let rule = "highway=trunk_link [0x09 road_class=4 road_speed=2 resolution 20]"
        XCTAssertEqual(try sheet(lines: rule, [picture(0x09, 0x10e04, .line)]), [])
    }

    func testAnUndrawnRoadTakesNoPicture() throws {
        let rule = "junction=roundabout & highway=primary [0x0c road_class=3 road_speed=1 resolution 19]"
        XCTAssertEqual(try sheet(lines: rule, [picture(0x0c, 0x10e04, .line)], undrawn: .of([.line: [0x0c]])), [])
    }

    private func sheet(
        lines: String = "",
        points: String = "",
        _ ported: [PortedCode],
        already: Set<String> = [],
        witnessed: Bool? = nil,
        painted: [ElementKind: Set<Int>] = [:],
        undrawn: UndrawnRules = UndrawnRules()
    ) throws -> [String] {
        try FileTools.write(lines + "\n", to: folder.appendingPathComponent("lines"))
        try FileTools.write(points + "\n", to: folder.appendingPathComponent("points"))
        let rules = DefaultRuleBookReader.book(from: folder)
        var seen = WitnessedRules()
        if let isOwnNumber = witnessed {
            for line in rules.allLines(forKind: "points") { seen.insert(line, .point, isOwnNumber: isOwnNumber) }
        }
        return UnclaimedSheet(
            rules: rules,
            reached: ReachedRules(claimed: [:], witnessed: seen),
            paint: TheirPaint(typDefined: painted),
            undrawn: undrawn,
            ported: ported
        ).lines(already: already)
    }

    private func picture(_ ours: Int, _ theirs: Int, _ kind: MapElementKind) -> PortedCode {
        PortedCode(ours: ours, theirs: theirs, kind: kind, meaning: "", witnesses: 5)
    }
}
