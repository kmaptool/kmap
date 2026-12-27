import XCTest

@testable import kmap

/// The passes in the order of a build, over a stand-in for the stock style, which is not in the
/// repository.
final class RulePassesTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")
    private let ruleFiles = ["points", "lines", "polygons", "relations"]
    private let woodland = "landuse=forest | landuse=wood [0x50"
    private let scrub = "natural=scrub [0x4f"

    /// The 2 shown earlier change only their resolution.
    private func surviving(_ line: Substring) -> Substring {
        for rewritten in [woodland, scrub] where line.hasPrefix(rewritten) { return Substring(rewritten) }
        return line
    }

    /// As the stock style spells them.
    private let anchors = [
        "points": [
            "amenity=drinking_water [0x5000 resolution 24]",
            "natural=spring [0x6511 resolution 24]"
        ],
        "polygons": [
            "landuse=forest | landuse=wood [0x50 resolution 20]",
            "natural=scrub [0x4f resolution 20]"
        ]
    ]

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-rules-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func runPasses(cyrillic: Bool = false, log: Log = Log(showing: .error)) throws {
        let passes = RulePasses.additions(StyleWords(cyrillic: cyrillic))
        try RulePasses.apply(passes, to: RuleFiles(directory: directory), log: log)
    }

    /// `relations` has no `<finalize>`.
    private func writeStandIn(withAnchors: Bool = true) throws {
        for name in ruleFiles {
            var lines = ["# stand-in for the stock \(name) file", "stock:first=yes [0x01 resolution 24]"]
            if withAnchors { lines += anchors[name] ?? [] }
            lines += ["stock:last=yes [0x02 resolution 24]", ""]
            if name != "relations" { lines += ["<finalize>", "name=* { name '${name}' }", ""] }
            try FileTools.write(lines.joined(separator: "\n"), to: directory.appendingPathComponent(name))
        }
    }

    private func read(_ name: String) throws -> String {
        try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
    }

    private func snapshot() throws -> [String: String] {
        try Dictionary(uniqueKeysWithValues: ruleFiles.map { ($0, try read($0)) })
    }

    private func markers(in text: String) -> [String] {
        text.split(separator: "\n").map(String.init)
            .filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("# --- kmap:") }
    }

    func testEveryStockLineSurvivesThePasses() throws {
        try writeStandIn()
        let before = try snapshot()
        try runPasses()
        for name in ruleFiles {
            let after = try read(name)
            for line in try XCTUnwrap(before[name]).split(separator: "\n") {
                // Woodland and scrub are shown earlier.
                let kept = surviving(line)
                XCTAssertTrue(after.contains(kept), "\(name) lost its stock line: \(line)")
            }
        }
    }

    func testThePassesWriteTheirBlocksIntoTheFilesTheyBelongTo() throws {
        try writeStandIn()
        try runPasses()
        for name in ["points", "lines", "polygons"] {
            XCTAssertGreaterThan(markers(in: try read(name)).count, 2, "\(name) got no kmap blocks")
        }
    }

    func testNoBlockIsWrittenTwice() throws {
        try writeStandIn()
        try runPasses()
        for name in ruleFiles {
            let found = markers(in: try read(name))
            XCTAssertEqual(found.count, Set(found).count, "\(name) carries a block twice")
        }
    }

    func testASecondRunChangesNothing() throws {
        try writeStandIn()
        try runPasses(cyrillic: true)
        let once = try snapshot()
        try runPasses(cyrillic: true)
        XCTAssertEqual(try snapshot(), once)
    }

    func testNothingAfterFinalizeDefinesAType() throws {
        // mkgmap refuses a type there.
        try writeStandIn()
        try runPasses()
        for name in ruleFiles where name != "relations" {
            let lines = try read(name).components(separatedBy: "\n")
            let at = try XCTUnwrap(lines.firstIndex(of: "<finalize>"), "\(name) lost its <finalize>")
            XCTAssertEqual(lines.filter { $0 == "<finalize>" }.count, 1, name)
            for line in lines[(at + 1)...] where !line.hasPrefix("#") {
                XCTAssertFalse(line.contains("[0x"), "\(name) defines a type after <finalize>: \(line)")
            }
            XCTAssertGreaterThan(
                markers(in: lines[..<at].joined(separator: "\n")).count,
                1,
                "\(name): the typed blocks belong ahead of <finalize>"
            )
        }
    }

    func testAnAnchoredBlockLandsImmediatelyAheadOfItsStockRule() throws {
        // First match wins.
        try writeStandIn()
        try runPasses()
        for (name, stockLines) in anchors {
            let text = try read(name)
            for stock in stockLines {
                let sought = String(surviving(Substring(stock)))
                let at = try XCTUnwrap(text.range(of: sought), sought).lowerBound
                XCTAssertFalse(
                    markers(in: String(text[..<at])).isEmpty,
                    "nothing was put ahead of \(stock)"
                )
            }
        }
    }

    func testScrubLaysAFloorAheadOfItsOwnNumber() throws {
        try writeStandIn()
        try runPasses()
        let lines = try read("polygons").components(separatedBy: "\n").filter { !$0.isEmpty }
        let floor = try XCTUnwrap(lines.firstIndex(of: "natural=scrub [0x5b resolution 18 continue]"))
        let texture = try XCTUnwrap(lines.firstIndex { $0.hasPrefix(scrub) })
        XCTAssertEqual(floor + 1, texture, "nothing may match a scrub between its floor and its own rule")
    }

    func testAStockRuleThatHasMovedIsReportedRatherThanGuessedAt() throws {
        try writeStandIn(withAnchors: false)
        let log = Log(showing: .debug)
        try runPasses(log: log)
        let warnings = log.snapshot().filter { $0.severity == .warn }
        XCTAssertGreaterThanOrEqual(warnings.count, 4, "one per anchored pass that found nothing")
    }

    func testAStyleWithoutRuleFilesIsLeftAlone() throws {
        try runPasses()
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
    }

    func testBothAlphabetsCarryTheSameBlocksInDifferentWords() throws {
        try writeStandIn()
        try runPasses()
        let latin = try snapshot()
        try writeStandIn()
        try runPasses(cyrillic: true)
        let cyrillic = try snapshot()

        XCTAssertNotEqual(latin["points"], cyrillic["points"], "the labels should differ")
        for name in ruleFiles {
            XCTAssertEqual(
                markers(in: try XCTUnwrap(latin[name])),
                markers(in: try XCTUnwrap(cyrillic[name])),
                name
            )
        }
        let hasCyrillic: (String) -> Bool = { $0.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) } }
        XCTAssertTrue(hasCyrillic(try XCTUnwrap(cyrillic["points"])))
    }

    /// mkgmap has its number in the search as soon as a rule draws it.
    func testNoRuleDrawsAVenueBeforeItsMovedNumberIsTakenOut() throws {
        try writeStandIn()
        try runPasses()
        for file in RuleFiles.drawing {
            let lines = try read(file).components(separatedBy: "\n")
            let rule = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("kmap:moved_number=yes") }, file)
            XCTAssertEqual(lines[..<rule].filter { !$0.hasPrefix("#") && $0.contains("[0x") }, [], file)
        }
    }

    func testEveryPassIsRunInItsPlace() {
        func names(_ passes: [any RulePass]) -> [String] { passes.map { String(describing: type(of: $0)) } }
        let words = StyleWords(cyrillic: true)
        let additions = names(RulePasses.additions(words))
        XCTAssertEqual(
            Set(additions),
            [
                "RepairLinkPass", "BusStopPass", "SummitHeightPass", "VolcanoPass", "ClimbingPass", "IconRepairPass",
                "PeakLabelPass", "InternetAccessPass", "SportLabelPass", "AreaPOIPass", "AbsentKindPass",
                "MovedNumberPass", "ProtectedAreaPass",
                "MilitaryGroundPass", "CliffPass", "GroundCoverPass", "LandPass", "WoodlandZoomPass", "ForestKindPass",
                "ScrubFloorPass", "PlateauRimPass", "ParkingPass", "LandformPass", "AerialwayPass", "TerrainPOIPass",
                "PassCategoryPass", "WaterSourcePass", "SpringPass", "BarrierSplitPass", "BarrierAccessPass",
                "TrailWarningPass", "FerrataEndPass", "AddressPass", "FoundPointPass", "FoundLinePass",
                "FoundPolygonPass", "VocabularyPass", "ClaimedBuildingPass"
            ]
        )
        XCTAssertEqual(additions.count, Set(additions).count)
        for (first, then) in [
            ("SummitHeightPass", "PeakLabelPass"), ("ClimbingPass", "SportLabelPass"),
            ("WoodlandZoomPass", "ForestKindPass"), ("BarrierSplitPass", "BarrierAccessPass"),
            ("FoundLinePass", "VocabularyPass"), ("FoundPointPass", "VocabularyPass"),
            ("FoundPolygonPass", "VocabularyPass"), ("VocabularyPass", "ClaimedBuildingPass"),
            ("ClaimedBuildingPass", "MovedNumberPass"), ("AreaPOIPass", "AbsentKindPass"),
            ("ClaimedBuildingPass", "AbsentKindPass"), ("AbsentKindPass", "MovedNumberPass")
        ] { XCTAssertLessThan(additions.firstIndex(of: first) ?? .max, additions.firstIndex(of: then) ?? .min, then) }
        XCTAssertEqual(additions.last, "MovedNumberPass")
        XCTAssertEqual(
            names(RulePasses.choices(StyleChoices())),
            ["HidePass", "TrailZoomPass", "OverviewPass", "ZoomPlanPass"]
        )
        XCTAssertEqual(
            names(RulePasses.labels(StyleChoices(descriptions: .inName, cyrillic: true))),
            ["OperatorPass", "DefaultNamePass", "RussianLabelPass", "RawValuePass", "DescriptionLabelPass"]
        )
        XCTAssertEqual(names(RulePasses.labels(StyleChoices())), ["OperatorPass", "DefaultNamePass"])
    }
}
