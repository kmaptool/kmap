import XCTest

@testable import kmap

final class RoadTwinOptionsTests: XCTestCase {
    private static let rules = """
        highway=path [0x16 road_class=0 road_speed=0 resolution 22]
        highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
        waterway=stream [0x18 resolution 22]
        """

    private static let typ = """
        [_line]
        Type=0x16
        Xpm="32 1 2 1"
        "! c #303030"
        ". c none"
        "!!!..!!!..!!!..!!!..!!!..!!!..!!"
        [end]
        """

    private func root() throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("twin-options-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    func testOnlyARoadTheBuildsTypDrawsIsTwinned() throws {
        let pipeline = PipelineFixture.pipeline(workRoot: try root())
        let work = pipeline.recipe.workDirectory
        let rules = work.appendingPathComponent("style", isDirectory: true)
        try write(Self.rules, to: rules.appendingPathComponent("lines"))
        let typ = work.appendingPathComponent("typ/style.txt")
        try write(Self.typ, to: typ)

        let twinned = try pipeline.roadTwins(in: RuleFiles(directory: rules), typ: typ)
        XCTAssertEqual(twinned.rules, 1)
        XCTAssertEqual(twinned.roads, [0x16])
        let lines = try String(contentsOf: rules.appendingPathComponent("lines"), encoding: .utf8)
        XCTAssertTrue(lines.contains("[0x16 road_class=0 road_speed=0 resolution 24 continue]"), lines)
        XCTAssertTrue(lines.contains("highway=path [0x11f16 resolution 22]"), lines)
        XCTAssertTrue(lines.contains("highway=residential [0x06 road_class=0 road_speed=2 resolution 22]"), lines)
        XCTAssertNotNil(TypSource.parse(try String(contentsOf: typ, encoding: .utf8)).section(.line, 0x11f16))
    }

    func testTheUsersOwnTypIsNeverEdited() throws {
        let pipeline = PipelineFixture.pipeline(workRoot: try root())
        let rules = pipeline.recipe.workDirectory.appendingPathComponent("style", isDirectory: true)
        try write(Self.rules, to: rules.appendingPathComponent("lines"))
        let users = try root().appendingPathComponent("mine.txt")
        try write(Self.typ, to: users)

        XCTAssertEqual(try pipeline.roadTwins(in: RuleFiles(directory: rules), typ: users).rules, 0)
        XCTAssertEqual(try String(contentsOf: users, encoding: .utf8), Self.typ)
        XCTAssertEqual(try String(contentsOf: rules.appendingPathComponent("lines"), encoding: .utf8), Self.rules)
    }

    func testNoTypTwinsNothing() throws {
        let pipeline = PipelineFixture.pipeline(workRoot: try root())
        let rules = pipeline.recipe.workDirectory.appendingPathComponent("style", isDirectory: true)
        try write(Self.rules, to: rules.appendingPathComponent("lines"))
        XCTAssertEqual(try pipeline.roadTwins(in: RuleFiles(directory: rules), typ: nil).rules, 0)
    }

    func testAViaFerrataKeepsItsLineOnlyOverATwinnedRoad() throws {
        func section(_ code: Int) -> String {
            "[_line]\nType=\(TypeMeaning.hex(code))\nXpm=\"0 0 1 0\"\n\"! c #303030\"\n[end]\n"
        }
        func fitted(painting codes: [Int]) throws -> [Int] {
            let root = try root(), look = root.appendingPathComponent("look.txt")
            try write(codes.map(section).joined(), to: look)
            let pipeline = PipelineFixture.pipeline(workRoot: root) {
                $0.style = MapStyle(
                    id: "typ:look",
                    name: "look",
                    summary: "",
                    origin: .importedTYP(look),
                    styleDirectory: nil,
                    typURL: look,
                    familyID: 1,
                    productID: 1
                )
            }
            let rules = RuleFiles(directory: pipeline.recipe.workDirectory.appendingPathComponent("style"))
            let copy = pipeline.recipe.workDirectory.appendingPathComponent("typ/style.txt")
            try write(
                "highway=via_ferrata [0x37 resolution 22]\nhighway=path [0x0e road_class=0 road_speed=0 resolution 22]\n",
                to: rules.url("lines")
            )
            try FerrataGradePass().apply(to: rules, log: Log())
            try write(codes.map(section).joined(), to: copy)
            try pipeline.fit(rules.directory, typ: copy)
            return try XCTUnwrap(rules.text("lines")).components(separatedBy: "\n").compactMap { RuleText.code(of: $0) }
        }
        let path = FerrataRules.pathCode, line = FerrataRules.plainCode
        let both = try fitted(painting: [path, line])
        XCTAssertEqual(both.filter { $0 == line }.count, 6, "every grade is drawn on the line of the via ferrata")
        XCTAssertFalse(try fitted(painting: [path]).contains(line), "no picture for the line")
        XCTAssertFalse(try fitted(painting: [line]).contains(line), "no twin for the road")
    }
}
