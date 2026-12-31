import XCTest

@testable import kmap

/// With the mkgmap of this machine, so that a rule moved in a new version is noticed.
final class StyleMakerTests: XCTestCase {
    private struct Prepared {
        let maker: StyleMaker
        let plain: MapStyle
        let log: Log
        let runner = ProcessRunner()
    }

    private func prepared() throws -> Prepared {
        try RealMkgmap.install()
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        try XCTSkipUnless(toolchain.findMkgmap() != nil, "mkgmap could not be probed")
        return Prepared(
            maker: StyleMaker(toolchain: toolchain),
            plain: try XCTUnwrap(StyleCatalog().style(id: "plain")),
            log: Log(showing: .info)
        )
    }

    private func ruleFiles() throws -> [String: String] {
        var out: [String: String] = [:]
        for name in ["points", "lines", "polygons", "relations"] {
            out[name] = try String(
                contentsOf: StyleFolders.base.appendingPathComponent(name),
                encoding: .utf8
            )
        }
        return out
    }

    func testEveryAnchoredPassFindsItsStockRule() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, choices: StyleChoices(cyrillic: true), log: it.log, runner: it.runner)
        let complaints = it.log.snapshot().filter { $0.severity == .warn }.map(\.text)
        XCTAssertTrue(complaints.isEmpty, "this mkgmap's stock style has moved: \(complaints)")
    }

    func testTheRealStyleCarriesEveryBlockOnceAndNoTypeAfterFinalize() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        for (name, text) in try ruleFiles() {
            let lines = text.components(separatedBy: "\n")
            let blocks = lines.filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("# --- kmap:") }
            XCTAssertEqual(blocks.count, Set(blocks).count, "\(name) carries a block twice")
            guard let finalize = lines.firstIndex(of: "<finalize>") else { continue }
            for line in lines[(finalize + 1)...] where !line.hasPrefix("#") {
                XCTAssertFalse(line.contains("[0x"), "\(name) defines a type after <finalize>: \(line)")
            }
        }
    }

    /// Passes that keep the user's choices would skip it.
    func testNoRuleOfKmapsOwnReadsAsAimedByHand() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        for (name, text) in try ruleFiles() {
            for line in text.components(separatedBy: "\n") where line.contains(RuleReassignment.mark) {
                XCTFail("\(name): \(line)")
            }
        }
    }

    /// The first match wins.
    func testNoRuleStandsBehindTheRuleForEveryValueOfItsKey() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        for (name, text) in try ruleFiles() {
            var at = text.startIndex
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                defer { at = text.index(at, offsetBy: line.count + 1, limitedBy: text.endIndex) ?? text.endIndex }
                guard !line.hasPrefix("#"), let type = line.range(of: "[0x") else { continue }
                let condition = line[..<type.lowerBound]
                    .replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
                for term in condition.allMatches("[a-z_:]+=[a-z_0-9]+") {
                    let parts = term.split(separator: "=")
                    guard let every = RuleText.catchAll(for: String(parts[0]), in: text), every < at,
                        !text[every..<at].contains("\(parts[0])!=\(parts[1])")
                    else { continue }
                    XCTFail("\(name): `\(line)` never fires, the rule for every \(parts[0]) answers first")
                }
            }
        }
    }

    /// An edit that finds nothing gives no error.
    func testEveryRenumberedStockRuleIsFoundInTheRealStyle() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        let files = try ruleFiles()
        for moved in RenumberedRule.all {
            let typed = moved.new.components(separatedBy: "\n").filter { $0.contains("[0x") }
                .compactMap { $0.components(separatedBy: " resolution").first }
            for rule in typed {
                XCTAssertTrue(files[moved.file]?.contains(rule) == true, "\(moved.name) was not renumbered: \(rule)")
            }
        }
    }

    func testPreparingAgainWithTheSameChoicesChangesNothing() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        let once = try ruleFiles()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        XCTAssertEqual(try ruleFiles(), once)
    }

    func testTheAlphabetOfTheLabelsFollowsTheChoice() async throws {
        let it = try prepared()
        let cyrillic: (String) -> Bool = { $0.unicodeScalars.contains { (0x400...0x4FF).contains($0.value) } }
        try await it.maker.prepare(it.plain, choices: StyleChoices(cyrillic: false), log: it.log, runner: it.runner)
        XCTAssertFalse(
            cyrillic(try XCTUnwrap(try ruleFiles()["points"])),
            "a Latin build must not carry Russian labels"
        )
        try await it.maker.prepare(it.plain, choices: StyleChoices(cyrillic: true), log: it.log, runner: it.runner)
        XCTAssertTrue(cyrillic(try XCTUnwrap(try ruleFiles()["points"])))
    }

    /// `--check-styles` prints the errors and exits with 0.
    func testMkgmapReadsEveryVariantOfTheStyle() async throws {
        let it = try prepared()
        let java = try XCTUnwrap(Toolchain(settings: SettingsStore()).findJava(), "no Java")
        let jar = try XCTUnwrap(Toolchain(settings: SettingsStore()).findMkgmap()?.url)
        let style = try XCTUnwrap(it.plain.styleDirectory)
        let everything = Set(HideableFeatures.all.map(\.id))
        for carrier in DescriptionCarrier.allCases {
            for cyrillic in [false, true] {
                for hidden in [Set<String>(), everything] {
                    try await it.maker.prepare(
                        it.plain,
                        choices: StyleChoices(descriptions: carrier, hidden: hidden, cyrillic: cyrillic),
                        log: it.log,
                        runner: it.runner
                    )
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: java.path)
                    process.arguments =
                        java.options + [
                            "-jar", jar.path, "--style-file=\(style.path)", "--check-styles"
                        ]
                    let pipe = Pipe()
                    process.standardOutput = pipe
                    process.standardError = pipe
                    try process.run()
                    let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    process.waitUntilExit()
                    let variant = "\(carrier), cyrillic \(cyrillic), \(hidden.count) hidden"
                    XCTAssertFalse(said.contains("Error in style"), "\(variant): \(said)")
                    XCTAssertFalse(said.contains("could not open style"), "\(variant): \(said)")
                    XCTAssertTrue(said.contains("finished check-styles"), "\(variant): \(said)")
                }
            }
        }
    }

    func testMkgmapReadsTheStockRulesWithTwinnedRoads() async throws {
        let it = try prepared()
        let java = try XCTUnwrap(Toolchain(settings: SettingsStore()).findJava(), "no Java")
        let jar = try XCTUnwrap(Toolchain(settings: SettingsStore()).findMkgmap()?.url)
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        let source = try XCTUnwrap(it.plain.styleDirectory)
        let style = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("twinned-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: source, to: style)
        addTeardownBlock { try? FileManager.default.removeItem(at: style) }

        let split = try RoadTwins(finest: 24).apply(to: RuleFiles(directory: style)) { roads, _ in
            Dictionary(uniqueKeysWithValues: roads.filter { $0 <= 0x1f }.map { ($0, 0x11f00 | $0) })
        }
        XCTAssertGreaterThan(split, 0)
        let rules = try String(contentsOf: style.appendingPathComponent("lines"), encoding: .utf8)
        let steps = "\nhighway=steps [0x11f0f resolution 24]\n"
        XCTAssertTrue(rules.contains(steps), "the twin's condition is its own rule's")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: java.path)
        process.arguments = java.options + ["-jar", jar.path, "--style-file=\(style.path)", "--check-styles"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        XCTAssertFalse(said.contains("Error in style"), said)
        XCTAssertFalse(said.contains("invalid type"), said)
        XCTAssertTrue(said.contains("finished check-styles"), said)
    }

    /// Their map has 1 picture of a wood and 1 of scrub.
    func testTheFloorOfAWoodTakesTheirOnlyPicture() async throws {
        let it = try prepared()
        let folder = try await it.maker.neutralRules(log: it.log, runner: it.runner)
        defer { FileTools.removeIfPresent(folder) }
        let numbers = ObjectNumbers(directory: folder)
        let seen = Sighting(count: 900, extent: 90_000)
        var given: [String: [RuledNumbers: [String: Sighting]]] = [:]
        for (tag, code) in [("natural=wood", "A52"), ("natural=scrub", "A4c")] {
            let pair = tag.components(separatedBy: "=")
            let ruled = try XCTUnwrap(numbers.read(.polygon, [pair[0]: pair[1]], area: 100).numbers)
            given[tag] = [ruled: [code: seen]]
        }
        let ported = PortMapping(
            codesByTag: ["natural=wood": ["A52": 900], "natural=scrub": ["A4c": 900]],
            rules: try XCTUnwrap(RuleSetIndex.read(styleDirectory: folder)),
            theirZooms: ["A52": [18: 1, 24: 1], "A4c": [18: 1, 24: 1]],
            byNumbers: given
        ).ported()
        let theirs = Dictionary(uniqueKeysWithValues: ported.map { ($0.ours, $0.theirs) })
        XCTAssertEqual([0x50, 0x59, 0x4f, 0x5b].map { theirs[$0] }, [0x52, 0x52, 0x4c, 0x4c])
    }

    func testTheChoicesAnOwnFolderDoesNotTakeAreNamed() {
        XCTAssertEqual(StyleMaker.choicesNotApplied(StyleChoices()), [])
        var choices = StyleChoices()
        choices.hidden = ["amenity-cafe"]
        choices.descriptions = .street
        choices.cyrillic = true
        XCTAssertEqual(StyleMaker.choicesNotApplied(choices), ["hidden features", "descriptions", "Russian labels"])
    }

    private func recovered(_ sheet: Data) throws -> MapStyle {
        let name = "maker-\(UUID().uuidString.prefix(8))".lowercased()
        let typ = TypLibrary.directory.appendingPathComponent(name + ".txt")
        let kept = TypKeptFiles.sheetsDirectory().appendingPathComponent(name + ".txt")
        Folders.ensure(kept.deletingLastPathComponent())
        try FileTools.write("[_id]\nFID=6324\nProductCode=1\n[end]\n", to: typ)
        try FileTools.write(sheet, to: kept)
        let style = try XCTUnwrap(StyleCatalog.libraryStyle(at: typ))
        addTeardownBlock {
            for url in [typ, kept, StyleFolders.recovered(for: typ)] { FileTools.removeIfPresent(url) }
        }
        return style
    }

    private let sheet = """
        @@ points
        - amenity=taxi [0x2f19 resolution 24]
        + amenity=taxi [0x2f01 resolution 24 default_name 'Telephone']
        - amenity=bench [0x9999 resolution 24]
        + amenity=bench [0x2f01 resolution 24]
        @@ lines
        - waterway=canal [0x33 resolution 21]  # kmap: not the river's number
        + waterway=canal [0x10901 resolution 20-20 continue]
        + waterway=canal [0x33 resolution 21]
        """

    func testASheetIsAppliedToRulesMadeWithTheChoicesOfTheBuild() async throws {
        let it = try prepared()
        let style = try recovered(Data(sheet.utf8)), folder = RuleFiles(directory: try XCTUnwrap(style.styleDirectory))
        XCTAssertNotEqual(folder.directory, StyleFolders.base)
        let cafe = try XCTUnwrap(HideableFeatures.feature(id: "amenity-cafe"))
        let choices = StyleChoices(descriptions: .street, hidden: [cafe.id], cyrillic: true)
        try await it.maker.prepare(style, choices: choices, log: it.log, runner: it.runner)

        let points = try XCTUnwrap(folder.text("points")), lines = try XCTUnwrap(folder.text("lines"))
        let telephone = try XCTUnwrap(
            WordList.rows(of: StyleAssets.defaultNameTranslations).first { $0.key == "Telephone" }
        ).value
        XCTAssertTrue(points.contains("\namenity=taxi [0x2f01 resolution 24 default_name '\(telephone)']"))
        XCTAssertTrue(points.contains(cafe.substitutions[0].new), "hidden")
        XCTAssertTrue(points.contains("# --- kmap: descriptions"))
        XCTAssertTrue(
            lines.contains(
                "\nwaterway=canal [0x10901 resolution 19-19 continue]  \(RuleReassignment.sheetMark)\nwaterway=canal [0x33 "
            ),
            "there is no 20 to draw at"
        )
        XCTAssertFalse(try XCTUnwrap(RuleFiles(directory: StyleFolders.base).text("lines")).contains("0x10901"))
        let said = it.log.snapshot()
        XCTAssertTrue(said.contains { $0.text.contains("recovered rule set ready") && $0.text.contains("2 reassign") })
        XCTAssertEqual(said.filter { $0.severity == .warn && $0.text.contains("amenity=bench") }.count, 1)
    }

    func testTheRulesAreStampedAndMadeAgainOnlyForAnotherSheetOrChoice() async throws {
        let it = try prepared()
        let style = try recovered(Data(sheet.utf8)), folder = RuleFiles(directory: try XCTUnwrap(style.styleDirectory))
        var choices = StyleChoices()
        try await it.maker.prepare(style, choices: choices, log: it.log, runner: it.runner)
        let marker = try XCTUnwrap(it.maker.marker(of: style, choices: choices))
        XCTAssertEqual(
            marker,
            StyleIdentity.recovered(choices, sheet: RecoveredSheet(text: sheet, typ: MapPalette.source(of: style)))
        )
        XCTAssertEqual(folder.text(StyleFolders.marker), marker)
        XCTAssertEqual(it.maker.marker(of: it.plain, choices: choices), StyleIdentity.base(choices))

        try folder.write("left as it was", to: "info")
        try await it.maker.prepare(style, choices: choices, log: it.log, runner: it.runner)
        XCTAssertEqual(folder.text("info"), "left as it was")
        choices.cyrillic = true
        try await it.maker.prepare(style, choices: choices, log: it.log, runner: it.runner)
        XCTAssertEqual(folder.text("info"), StyleAssets.styleInfo)
        XCTAssertEqual(folder.text(StyleFolders.marker), it.maker.marker(of: style, choices: choices))
    }

    func testASheetThatIsNotTextStopsTheBuild() async throws {
        let it = try prepared()
        let style = try recovered(Data([0xff, 0xfe, 0xc3, 0x28]))
        do {
            try await it.maker.prepare(style, log: it.log, runner: it.runner)
            XCTFail("built without the sheet")
        } catch StyleError.sheetUnreadable {}
    }

    func testTheBaseHasItsDescriptionMetricContoursAndTheHideCatalogue() async throws {
        let it = try prepared()
        let base = RuleFiles(directory: StyleFolders.base)
        let cafe = try XCTUnwrap(HideableFeatures.feature(id: "amenity-cafe"))
        let choices = StyleChoices(descriptions: .street, hidden: [cafe.id])
        try await it.maker.prepare(it.plain, choices: choices, log: it.log, runner: it.runner)
        XCTAssertEqual(base.text("info"), StyleAssets.styleInfo)
        XCTAssertEqual(base.text("inc/contour_lines"), StyleAssets.contourLinesMetric)
        XCTAssertTrue(try XCTUnwrap(base.text("points")).contains("# --- kmap: descriptions"))
        let catalogue = try XCTUnwrap(base.text("hideable.txt"))
        XCTAssertTrue(catalogue.contains("amenity-cafe"), "what is hidden can be shown again")

        FileTools.removeIfPresent(HideableCatalogue.url)
        try await it.maker.prepare(it.plain, choices: choices, log: it.log, runner: it.runner)
        XCTAssertEqual(base.text("hideable.txt"), catalogue)
    }

    func testAPersonsReassignmentIsAppliedToTheFinishedRules() async throws {
        let it = try prepared()
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        let before = StyleIdentity.base(StyleChoices())
        XCTAssertFalse(FileTools.exists(RuleReassignments.file))
        addTeardownBlock { FileTools.removeIfPresent(RuleReassignments.file) }
        try FileTools.write(
            "@@ points\n- amenity=taxi [0x2f19 resolution 24]\n+ amenity=taxi [0x2f02 resolution 24]\n",
            to: RuleReassignments.file
        )
        XCTAssertNotEqual(StyleIdentity.base(StyleChoices()), before, "the rules are made again")
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        XCTAssertTrue(try XCTUnwrap(try ruleFiles()["points"]).contains("\namenity=taxi [0x2f02 resolution 24]"))
        XCTAssertTrue(it.log.snapshot().contains { $0.text.hasPrefix("1 of your type reassignment(s)") })

        // Saved by an editor in another encoding.
        try FileTools.write(Data([0xEF, 0xF0, 0xE0]), to: RuleReassignments.file)
        try await it.maker.prepare(it.plain, log: it.log, runner: it.runner)
        XCTAssertTrue(
            it.log.snapshot().contains { $0.text.hasPrefix("your type reassignments are not applied") },
            "or a map without them has no reason"
        )
    }

    func testAShippedStyleHasItsTypWrittenAgain() async throws {
        let it = try prepared()
        let palette = ShippedPalette.all[0], style = try XCTUnwrap(StyleCatalog().style(id: ShippedPalette.all[0].id))
        try FileTools.write("edited", to: palette.typURL)
        try await it.maker.prepare(style, log: it.log, runner: it.runner)
        XCTAssertEqual(try String(contentsOf: palette.typURL, encoding: .utf8), try palette.typText())
    }

    func testAPersonsFolderIsLeftAsItIsAndWhatItDoesNotTakeIsSaid() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("own-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        try FileTools.write("a=b [0x01]", to: folder.appendingPathComponent("lines"))
        let style = MapStyle(
            id: "dir:own",
            name: "own",
            summary: "",
            origin: .customDirectory(folder),
            styleDirectory: folder,
            typURL: nil,
            familyID: 1,
            productID: 1
        )
        let maker = StyleMaker(toolchain: Toolchain(settings: SettingsStore())), log = Log(showing: .info)
        XCTAssertNil(maker.marker(of: style, choices: StyleChoices()))
        try await maker.prepare(style, log: log, runner: ProcessRunner())
        XCTAssertTrue(log.snapshot().isEmpty)
        try await maker.prepare(style, choices: StyleChoices(hidden: ["x"]), log: log, runner: ProcessRunner())
        XCTAssertEqual(log.snapshot().filter { $0.severity == .warn && $0.text.contains("hidden features") }.count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["lines"])
    }
}
