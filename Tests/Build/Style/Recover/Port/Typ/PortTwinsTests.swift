import XCTest

@testable import kmap

final class PortTwinsTests: XCTestCase {
    func testALinkDrawnAsItsRoadBorrowsTheRoadsTwin() throws {
        let rules = try index(
            lines: """
                highway=primary [0x03 road_class=3 road_speed=5 resolution 18]
                highway=secondary [0x04 road_class=2 road_speed=4 resolution 19]
                highway=primary_link | highway=secondary_link [0x08 road_class=2 road_speed=3 resolution 21]
                """
        )
        let evidence = [
            "highway=primary": ["L11f15": 1400],
            "highway=secondary": ["L11f16": 2000],
            "highway=primary_link": ["L11f15": 575],
            "highway=secondary_link": ["L11f16": 367]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        let twins = PortTwins.twinsAs(ported, rules: rules)
        XCTAssertEqual(twins.map(\.ours), [0x08])
        XCTAssertEqual(twins.map(\.meaning), ["highway=secondary_link"])
        XCTAssertEqual(twins.map(\.as), [0x04])
        let typ = PortTyp.typ(
            from: TypSource.parse(""),
            ported: [],
            familyID: nil,
            productID: nil,
            codePage: nil,
            twinsAs: twins
        )
        XCTAssertTrue(typ.contains("; kmap:twin-as 0x08 highway=secondary_link 0x04"), typ)
    }

    func testTheBorrowingIsReadFromTheTyp() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "twin-as-\(UUID().uuidString).txt"
        )
        try "; kmap:twin-as 0x08 highway=secondary_link 0x04\n; kmap:twin-as 0x08 highway=tertiary_link 0x05\n"
            .write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let read = PortTwins.twinBorrowing(in: url)
        XCTAssertEqual(read[0x08]?.map(\.tag), ["highway=secondary_link", "highway=tertiary_link"])
        XCTAssertEqual(read[0x08]?.map(\.as), [0x04, 0x05])
    }

    private func index(lines: String) throws -> RuleSetIndex {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("port-twins-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        try lines.write(to: dir.appendingPathComponent("lines"), atomically: true, encoding: .utf8)
        return try XCTUnwrap(RuleSetIndex.read(styleDirectory: dir))
    }

    /// The rival is drawn as the road itself.
    func testARoadBorrowsNoTwinOfItsOwn() throws {
        let rules = try index(
            lines: "highway=service | highway=busway [0x07 road_class=0 road_speed=2 resolution 21]"
        )
        let port = PortedCode(
            ours: 0x07,
            theirs: 0x11f15,
            kind: .line,
            meaning: "highway=service",
            witnesses: 9,
            rivals: [PortRival(theirs: 0x11f16, meaning: "highway=busway", witnesses: 3)]
        )
        let twin = PortedCode(ours: 0x07, theirs: 0x11f16, kind: .line, meaning: "highway=busway", witnesses: 3)
        XCTAssertTrue(PortTwins.twinsAs([port, twin], rules: rules).isEmpty)
    }
}
