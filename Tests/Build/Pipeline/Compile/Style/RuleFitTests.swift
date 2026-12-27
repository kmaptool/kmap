import XCTest

@testable import kmap

final class RuleFitTests: XCTestCase {
    private static let lines = """
        barrier=hedge [0x3e resolution 24]
        barrier=fence [0x17 resolution 24]
        aeroway=taxiway [0x10900 resolution 24 continue]
        """
    private static let polygons = """
        building=* & building!=no & (amenity=*) [0x36 resolution 24 continue]
        leisure=stadium [0x33 resolution 20]
        building=* & building!=no [0x13 resolution 24]
        """

    private static let roads = """
        highway=path [0x16 road_class=0 road_speed=0 resolution 22]
        highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
        waterway=stream [0x18 resolution 22]
        """

    private static let roadTyp = """
        [_line]
        Type=0x16
        Xpm="32 1 2 1"
        "! c #303030"
        ". c none"
        "!!!..!!!..!!!..!!!..!!!..!!!..!!"
        [end]
        """

    /// A number of kmap's own means nothing to a receiver.
    func testWithNoTypEveryNumberOfKmapsOwnGoesBack() throws {
        let build = PipelineFixture.context(workRoot: try root())
        let rules = try snapshot(of: build)
        try RuleFit(context: build, typ: nil).fit(RuleFiles(directory: rules))
        let lines = try read(rules, "lines")
        XCTAssertTrue(lines.contains("barrier=hedge [0x17 resolution 24]"), lines)
        XCTAssertTrue(lines.contains("aeroway=taxiway [0x27 resolution 24 continue]"), lines)
        let polygons = try read(rules, "polygons")
        XCTAssertTrue(polygons.contains("leisure=stadium [0x19 resolution 20]"), polygons)
        XCTAssertFalse(polygons.contains("[0x36"), polygons)
        XCTAssertTrue(polygons.contains("building=* & building!=no [0x13 resolution 24]"), polygons)
    }

    func testAFolderOfTheUsersOwnWithNoTypIsCompiledAsItIs() throws {
        let build = try ownFolder()
        let rules = try snapshot(of: build)
        try RuleFit(context: build, typ: nil).fit(RuleFiles(directory: rules))
        XCTAssertEqual(try read(rules, "lines"), Self.lines)
        XCTAssertEqual(try read(rules, "polygons"), Self.polygons)
    }

    /// Back to the number its TYP paints, not silenced.
    func testAFolderOfTheUsersOwnFollowsItsTyp() throws {
        let typ = try root().appendingPathComponent("ported.txt")
        try """
        ; \(StylePort.forOurNumbers)
        [_line]
        Type=0x17
        Xpm="0 0 1 0"
        "1 c #303030"
        [end]
        [_polygon]
        Type=0x13
        Xpm="0 0 1 0"
        "1 c #606060"
        [end]
        """.write(to: typ, atomically: true, encoding: .utf8)
        let build = try ownFolder(typ: typ)
        let rules = try snapshot(of: build)
        try RuleFit(context: build, typ: nil).fit(RuleFiles(directory: rules))
        let lines = try read(rules, "lines")
        XCTAssertTrue(lines.contains("barrier=hedge [0x17 resolution 24]"), lines)
        XCTAssertTrue(lines.contains("barrier=fence [0x17 resolution 24]"), lines)
        XCTAssertFalse(try read(rules, "polygons").contains("[0x36"))
    }

    func testTheRulesOfAMovedRepairMarkMoveToo() throws {
        let build = try ownFolder(), rules = try snapshot(of: build)
        try FileTools.write(
            "kmap:repair=* [0x0d road_class=0 road_speed=0 resolution 22]\n",
            to: rules.appendingPathComponent("lines")
        )
        let typ = TypAugment.Result(
            url: rules.appendingPathComponent("none.typ"),
            added: [],
            refusal: nil,
            moved: [.line: [0x0d: 0x16]]
        )
        let fitted = try XCTUnwrap(try RuleFit(context: build, typ: typ).rules())
        XCTAssertEqual(fitted.lastPathComponent, "style")
        XCTAssertTrue(try read(fitted, "lines").contains("[0x16 road_class=0"))
    }

    /// Whatever the TYP uses their number for. Nothing can be added to a compiled one.
    func testTheEndsOfAViaFerrataHaveTheClimberInEveryStyle() throws {
        let icon = { (label: String) in
            "[_point]\nType=0x66\nSubType=0x0a\nDayXpm=\"1 1 1 1\"\n\"a c #000000\"\n\"a\"\nString=0x00,\(label)\n[end]\n"
        }
        for (text, isMoved) in [("", false), (icon("Wood"), true), (icon("Via ferrata"), false)] {
            let url = try root().appendingPathComponent("own.txt")
            try FileTools.write(text + "[_line]\nType=0x17\nXpm=\"0 0 1 0\"\n\"1 c #303030\"\n[end]\n", to: url)
            let build = try ownFolder(typ: url), rules = try snapshot(of: build)
            try FileTools.write(
                "kmap:ferrata_end=yes [0x660a resolution 22 continue]\n",
                to: rules.appendingPathComponent("points")
            )
            let typ = try XCTUnwrap(TypAugment.prepare(url, into: try root().appendingPathComponent("typ")))
            let fitted = try XCTUnwrap(try RuleFit(context: build, typ: typ).rules())
            let line = try read(fitted, "points"), code = try XCTUnwrap(RuleText.code(of: line, kind: .point), line)
            XCTAssertEqual(code != 0x660a, isMoved)
            let compiled = try XCTUnwrap(MapPalette.source(at: typ.url))
            XCTAssertEqual(compiled.section(.point, code)?.englishLabel, "Via ferrata")
        }
    }

    func testWithoutATypTheEndsOfAViaFerrataAreLeftOut() throws {
        let build = try ownFolder(), rules = try snapshot(of: build)
        try FileTools.write(
            "kmap:ferrata_end=yes [0x660a resolution 22 continue]\n",
            to: rules.appendingPathComponent("points")
        )
        try RuleFit(context: build, typ: nil).fit(RuleFiles(directory: rules))
        XCTAssertFalse(try read(rules, "points").contains("0x660a"))
    }

    /// Any other TYP leaves the rest to the receiver.
    func testATypForKmapsNumbersSilencesWhatItDoesNotPaint() throws {
        for marked in [false, true] {
            let typ = try root().appendingPathComponent("own.txt")
            try FileTools.write(
                (marked ? "; \(StylePort.forOurNumbers)\n" : "")
                    + "[_line]\nType=0x17\nXpm=\"0 0 1 0\"\n\"1 c #303030\"\n[end]\n",
                to: typ
            )
            let build = try ownFolder(typ: typ), rules = try snapshot(of: build)
            try FileTools.write("waterway=river [0x1f resolution 18]\n", to: rules.appendingPathComponent("lines"))
            try RuleFit(context: build, typ: nil).fit(RuleFiles(directory: rules))
            XCTAssertEqual(try read(rules, "lines").contains("waterway=river [0x1f"), !marked)
        }
    }

    func testOnlyARoadTheBuildsTypDrawsIsTwinned() throws {
        let build = PipelineFixture.context(workRoot: try root())
        let work = build.recipe.workDirectory
        let rules = work.appendingPathComponent("style", isDirectory: true)
        try write(Self.roads, to: rules.appendingPathComponent("lines"))
        let typ = work.appendingPathComponent("typ/style.txt")
        try write(Self.roadTyp, to: typ)

        let twinned = try RuleFit(context: build, typ: TypAugment.Result(url: typ, added: [], refusal: nil))
            .roadTwins(in: RuleFiles(directory: rules))
        XCTAssertEqual(twinned.rules, 1)
        XCTAssertEqual(twinned.roads, [0x16])
        let lines = try String(contentsOf: rules.appendingPathComponent("lines"), encoding: .utf8)
        XCTAssertTrue(lines.contains("[0x16 road_class=0 road_speed=0 resolution 24 continue]"), lines)
        XCTAssertTrue(lines.contains("highway=path [0x11f16 resolution 22]"), lines)
        XCTAssertTrue(lines.contains("highway=residential [0x06 road_class=0 road_speed=2 resolution 22]"), lines)
        XCTAssertNotNil(TypSource.parse(try String(contentsOf: typ, encoding: .utf8)).section(.line, 0x11f16))
    }

    func testTheUsersOwnTypIsNeverEdited() throws {
        let build = PipelineFixture.context(workRoot: try root())
        let rules = build.recipe.workDirectory.appendingPathComponent("style", isDirectory: true)
        try write(Self.roads, to: rules.appendingPathComponent("lines"))
        let users = try root().appendingPathComponent("mine.txt")
        try write(Self.roadTyp, to: users)

        XCTAssertEqual(
            try RuleFit(context: build, typ: TypAugment.Result(url: users, added: [], refusal: nil)).roadTwins(
                in: RuleFiles(directory: rules)
            ).rules,
            0
        )
        XCTAssertEqual(try String(contentsOf: users, encoding: .utf8), Self.roadTyp)
        XCTAssertEqual(try String(contentsOf: rules.appendingPathComponent("lines"), encoding: .utf8), Self.roads)
    }

    func testNoTypTwinsNothing() throws {
        let build = PipelineFixture.context(workRoot: try root())
        let rules = build.recipe.workDirectory.appendingPathComponent("style", isDirectory: true)
        try write(Self.roads, to: rules.appendingPathComponent("lines"))
        XCTAssertEqual(try RuleFit(context: build, typ: nil).roadTwins(in: RuleFiles(directory: rules)).rules, 0)
    }

    func testAViaFerrataKeepsItsLineOnlyOverATwinnedRoad() throws {
        func section(_ code: Int) -> String {
            "[_line]\nType=\(TypeMeaning.hex(code))\nXpm=\"0 0 1 0\"\n\"! c #303030\"\n[end]\n"
        }
        func fitted(painting codes: [Int]) throws -> [Int] {
            let root = try self.root(), look = root.appendingPathComponent("look.txt")
            try write(codes.map(section).joined(), to: look)
            let build = PipelineFixture.context(workRoot: root) {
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
            let rules = RuleFiles(directory: build.recipe.workDirectory.appendingPathComponent("style"))
            let copy = build.recipe.workDirectory.appendingPathComponent("typ/style.txt")
            try write(
                "highway=via_ferrata [0x37 resolution 22]\nhighway=path [0x0e road_class=0 road_speed=0 resolution 22]\n",
                to: rules.url("lines")
            )
            try FerrataGradePass().apply(to: rules, log: Log())
            try write(codes.map(section).joined(), to: copy)
            try RuleFit(context: build, typ: TypAugment.Result(url: copy, added: [], refusal: nil)).fit(rules)
            return try XCTUnwrap(rules.text("lines")).components(separatedBy: "\n").compactMap { RuleText.code(of: $0) }
        }
        let path = FerrataRules.pathCode, line = FerrataRules.plainCode
        let both = try fitted(painting: [path, line])
        XCTAssertEqual(both.filter { $0 == line }.count, 6, "every grade is drawn on the line of the via ferrata")
        XCTAssertFalse(try fitted(painting: [path]).contains(line), "no picture for the line")
        XCTAssertFalse(try fitted(painting: [line]).contains(line), "no twin for the road")
    }

    private func root() throws -> URL {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("fit-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func snapshot(of build: BuildContext) throws -> URL {
        let rules = build.recipe.workDirectory.appendingPathComponent("style", isDirectory: true)
        try FileManager.default.createDirectory(at: rules, withIntermediateDirectories: true)
        try Self.lines.write(to: rules.appendingPathComponent("lines"), atomically: true, encoding: .utf8)
        try Self.polygons.write(to: rules.appendingPathComponent("polygons"), atomically: true, encoding: .utf8)
        return rules
    }

    private func read(_ rules: URL, _ file: String) throws -> String {
        try String(contentsOf: rules.appendingPathComponent(file), encoding: .utf8)
    }

    private func ownFolder(typ: URL? = nil) throws -> BuildContext {
        let folder = try root()
        return PipelineFixture.context(workRoot: try root()) { recipe in
            recipe.style = MapStyle(
                id: "mine",
                name: "Mine",
                summary: "",
                origin: .customDirectory(folder),
                styleDirectory: folder,
                typURL: typ,
                familyID: 6300,
                productID: 1
            )
        }
    }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
}
