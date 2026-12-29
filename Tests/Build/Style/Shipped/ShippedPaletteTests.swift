import XCTest

@testable import kmap

final class ShippedPaletteTests: XCTestCase {
    /// By Package.swift, not by the number of folders.
    private var repository: URL {
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        while directory.path != "/",
            !FileManager.default.fileExists(
                atPath: directory.appendingPathComponent("Package.swift").path
            )
        {
            directory = directory.deletingLastPathComponent()
        }
        return directory
    }

    private var cartoPalette: URL { paletteFile(of: "osm-carto") }

    private func index() throws -> RuleSetIndex {
        let directory = try RealBaseStyle.preparedDirectory()
        return try XCTUnwrap(RuleSetIndex.read(styleDirectory: directory))
    }

    private func paletteFile(of id: String) -> URL {
        repository.appendingPathComponent("Assets/styles/\(id)/palette.txt")
    }

    func testTheCartoTableParsesWhole() throws {
        let palette = try StylePalette.read(
            String(contentsOf: cartoPalette, encoding: .utf8)
        )
        XCTAssertFalse(palette.name.isEmpty)
        XCTAssertGreaterThan(palette.polygons.count, 40, "the carto table styles the map's areas")
        XCTAssertGreaterThan(palette.lines.count, 25, "and its roads")
        XCTAssertEqual(Set(palette.polygons.map(\.code)).count, palette.polygons.count)
        XCTAssertEqual(Set(palette.lines.map(\.code)).count, palette.lines.count)
    }

    func testABrokenLineIsAnErrorNotAGap() {
        XCTAssertThrowsError(try StylePalette.read("poly 0x32 xx #aad3df Sea"))
        XCTAssertThrowsError(try StylePalette.read("poly 0x32 1 #aad3df"), "no name")
        XCTAssertThrowsError(try StylePalette.read("name A\nhill 0x32")) {
            XCTAssertEqual($0.localizedDescription, "palette line 2: unknown kind hill — hill 0x32")
        }
        XCTAssertThrowsError(try StylePalette.read("hexagon 0x32 1 #aad3df Sea"))
    }

    func testTheGeneratedTypHasEverySection() throws {
        let palette = try StylePalette.read(
            String(contentsOf: cartoPalette, encoding: .utf8)
        )
        let text = TypGenerator.text(from: palette, familyID: 6325)
        XCTAssertTrue(
            text.hasPrefix("; -*- coding: UTF-8 -*-"),
            "the coding line must stay on line 1"
        )
        XCTAssertTrue(text.contains("FID=6325"))
        XCTAssertEqual(
            text.components(separatedBy: "[_polygon]").count - 1,
            palette.polygons.count
        )
        XCTAssertEqual(
            text.components(separatedBy: "[_line]").count - 1,
            palette.lines.count
        )
        let order = text.components(separatedBy: "[_drawOrder]")[1]
            .components(separatedBy: "[end]")[0]
        for poly in palette.polygons {
            XCTAssertTrue(
                order.contains(String(format: "Type=0x%03x,", poly.code)),
                "0x\(String(poly.code, radix: 16)) missing from [_drawOrder]"
            )
        }
        XCTAssertEqual(
            text.components(separatedBy: "[end]").count - 1,
            palette.polygons.count + palette.lines.count + 2
        )
    }

    func testTheIconSectionsAreWholeAndDistinct() {
        let points = StyleAssets.cartoPoints
        let sections = points.components(separatedBy: "[_point]").count - 1
        XCTAssertGreaterThan(sections, 20, "the carto style ships POI icons")
        XCTAssertEqual(points.components(separatedBy: "[end]").count - 1, sections)
        let types = points.components(separatedBy: "\n")
            .filter { $0.hasPrefix("Type=") }
        XCTAssertEqual(Set(types).count, sections)
        XCTAssertEqual(
            points.components(separatedBy: "DayXpm=").count,
            points.components(separatedBy: "NightXpm=").count
        )
    }

    /// mkgmap refuses a whole file with an empty section.
    func testEverySectionAShippedStyleShipsNamesItsTypeExactlyOnce() throws {
        for shipped in ShippedPalette.all {
            for (what, text) in [("points", shipped.points), ("graphics", shipped.graphics)]
            where !text.isEmpty {
                let blocks = text.components(separatedBy: "[end]").dropLast()
                    .filter { $0.contains("[_") }
                for block in blocks {
                    let types = block.components(separatedBy: "\n")
                        .filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Type=") }
                    XCTAssertEqual(
                        types.count,
                        1,
                        "\(shipped.id) \(what): a section names \(types.count) types"
                    )
                }
            }
        }
    }

    func testTheIconsRideAlongInTheGeneratedTyp() throws {
        let carto = try XCTUnwrap(ShippedPalette.with(id: "osm-carto"))
        let text = try carto.typText()
        XCTAssertTrue(text.contains("[_point]"))
        XCTAssertTrue(text.contains("String=0x00,Restaurant"))
    }

    func testEveryShippedPaletteGeneratesACompleteTyp() throws {
        let all = ShippedPalette.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.familyID)).count, all.count)
        for shipped in all {
            let text = try shipped.typText()
            XCTAssertTrue(text.contains("FID=\(shipped.familyID)"), shipped.id)
            XCTAssertTrue(text.contains("[_drawOrder]"), shipped.id)
            XCTAssertGreaterThan(
                text.components(separatedBy: "[_polygon]").count,
                40,
                shipped.id
            )
        }
    }

    /// A roundabout has numbers of its own.
    func testEveryShippedPalettePaintsTheRoundaboutOverlays() throws {
        for shipped in ShippedPalette.all {
            let palette = try StylePalette.read(
                try String(contentsOf: paletteFile(of: shipped.id), encoding: .utf8)
            )
            let codes = Set(palette.lines.map(\.code))
            for code in 0x10801...0x10804 {
                XCTAssertTrue(codes.contains(code), "\(shipped.id) lacks line 0x\(String(code, radix: 16))")
            }
        }
    }

    /// There is no room for a border on each side.
    func testANarrowCasedLineIsDrawnInItsCasingAlone() throws {
        let palette = try StylePalette.read(
            "line 0x0e 1 #ffffff #ababab  Path\nline 0x10 2 #ededed #bbbbbb  Living street\nline 0x06 3 #ffffff #bbbbbb  Minor road"
        )
        let text = TypGenerator.text(from: palette, familyID: 6325)
        func section(_ code: String) -> String {
            text.components(separatedBy: "Type=\(code)\n")[1].components(separatedBy: "[end]")[0]
        }
        XCTAssertTrue(section("0x0e").contains("\"1 c #ababab\""))
        XCTAssertTrue(section("0x0e").contains("LineWidth=1"))
        XCTAssertFalse(section("0x0e").contains("BorderWidth"))
        XCTAssertTrue(section("0x10").contains("LineWidth=2"))
        XCTAssertFalse(section("0x10").contains("BorderWidth"))
        XCTAssertTrue(section("0x06").contains("LineWidth=1"))
        XCTAssertTrue(section("0x06").contains("BorderWidth=1"))
    }

    func testANoteAfterTheNameStaysOutOfIt() throws {
        let palette = try StylePalette.read(
            "poly 0x50 3 #77cc77  Forest  # filled, not theirs"
        )
        XCTAssertEqual(palette.polygons.first?.name, "Forest")
    }

    func testNightColoursSitOnTheWatchSteps() {
        for day in ["#f2efe9", "#aad3df", "#e892a2", "#000000", "#ffffff"] {
            let night = TypGenerator.night(of: day)
            for at in [1, 3, 5] {
                let from = night.index(night.startIndex, offsetBy: at)
                let channel = Int(night[from...night.index(after: from)], radix: 16)!
                XCTAssertTrue(
                    [0, 85, 170, 255].contains(channel),
                    "\(day) → \(night): channel \(channel) is off the steps"
                )
            }
        }
        XCTAssertNotEqual(TypGenerator.night(of: "#ffffff"), "#FFFFFF")
    }

    func testTheOpenTopoMapPatternsReplaceTheFlatColours() throws {
        let otm = try XCTUnwrap(ShippedPalette.with(id: "opentopomap"))
        let text = try otm.typText()

        // mkgmap takes the last section of a code.
        for code in ["0x50", "0x4f", "0x1a", "0x04"] {
            let sections =
                text.components(separatedBy: "[_polygon]\nType=\(code)\n")
                .count - 1
            XCTAssertEqual(sections, 1, "polygon \(code) appears \(sections) times")
        }
        XCTAssertTrue(text.contains("Xpm=\"32 32 4 1\""), "the patterns ride in, with night colours")

        XCTAssertTrue(
            text.range(of: "Type=0x57\nString=0x00,Coniferous forest") != nil,
            "conifer pattern on 0x57, named from the table"
        )
        XCTAssertTrue(
            text.range(of: "Type=0x58\nString=0x00,Broadleaved forest") != nil,
            "broadleaf pattern on 0x58, named from the table"
        )
        XCTAssertFalse(text.contains("String=0x02,"), "no label of theirs names another meaning")

        XCTAssertTrue(text.contains("Type=0x14"), "the rail rides in")
        XCTAssertTrue(text.contains("Type=0x6619\nString=0x00,"), "the icons ride in, named")

        let opened = ["[_polygon]", "[_line]", "[_point]", "[_id]", "[_drawOrder]"]
            .map { text.components(separatedBy: $0).count - 1 }.reduce(0, +)
        XCTAssertEqual(text.components(separatedBy: "[end]").count - 1, opened)
    }

    func testAGraphicsSectionForACodeThePaletteLacksIsNotAPolygon() throws {
        let palette = try StylePalette.read("poly 0x50 3 #77cc77 Forest")
        let graphics = """
            [_polygon]
            Type=0x77
            Xpm="0 0 1 0"
            "a c #123456"
            [end]
            [_line]
            Type=0x14
            Xpm="0 0 1 0"
            "a c #123456"
            [end]
            """
        let text = TypGenerator.text(from: palette, familyID: 1, graphics: graphics)
        XCTAssertFalse(
            text.contains("Type=0x77"),
            "a polygon with no palette entry has no draw order — dropped"
        )
        XCTAssertTrue(text.contains("Type=0x14"), "an extra line section is appended")
    }

    func testGraphicsWithWindowsLineEndingsStillOverride() throws {
        let palette = try StylePalette.read("poly 0x50 3 #77cc77 Forest")
        let graphics = "[_polygon] ; forest\r\nType=0x50\r\nXpm=\"0 0 1 0\"\r\n\"a c #123456\"\r\n[end]\r\n"
        let text = TypGenerator.text(from: palette, familyID: 1, graphics: graphics)
        XCTAssertTrue(text.contains("#123456"), "the pattern section replaced the flat one")
        XCTAssertFalse(text.contains("#77cc77"), "the flat twin is gone")
    }

    /// It is no number in mkgmap, which would refuse the TYP.
    func testAGraphicsSectionWithANoteAfterItsTypeReplacesNothing() throws {
        let palette = try StylePalette.read("poly 0x50 3 #77cc77 Forest")
        let graphics = "[_polygon]\nType=0x50 ; forest\nXpm=\"0 0 1 0\"\n\"a c #123456\"\n[end]\n"
        let text = TypGenerator.text(from: palette, familyID: 1, graphics: graphics)
        XCTAssertFalse(text.contains("0x50 ; forest"))
        XCTAssertTrue(text.contains("#77cc77"))
    }

    /// The colour would never be visible. The background is the exception, as the receiver paints
    /// it under everything.
    func testEveryColourAShippedPaletteCarriesLandsOnARuleOfOurs() throws {
        let rules = try index()
        for shipped in ShippedPalette.all {
            let palette = try StylePalette.read(
                try String(contentsOf: paletteFile(of: shipped.id), encoding: .utf8)
            )
            for polygon in palette.polygons where polygon.code != 0x4b {
                XCTAssertNotNil(
                    rules.meaning(.polygon, polygon.code),
                    "\(shipped.id) paints polygon "
                        + String(format: "0x%02x", polygon.code)
                        + " (\(polygon.name)), which no rule of ours emits"
                )
            }
            for line in palette.lines {
                XCTAssertNotNil(
                    rules.meaning(.line, line.code),
                    "\(shipped.id) paints line "
                        + String(format: "0x%02x", line.code)
                        + " (\(line.name)), which no rule of ours emits"
                )
            }
        }
    }

    /// The build adds its own red dashes, and would move the link off a used number.
    func testNoShippedPalettePaintsOverTheRepairLink() throws {
        for shipped in ShippedPalette.all {
            let palette = try StylePalette.read(
                try String(contentsOf: paletteFile(of: shipped.id), encoding: .utf8)
            )
            XCTAssertNil(palette.lines.first { $0.code == 0x0d }, shipped.id)
        }
    }

    /// The roads, their links and the numbers that fall back to them.
    func testTheTranscribedLooksLeaveTheDevicesLinesToTheDevice() throws {
        let deviceDrawn =
            [0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x08, 0x09, 0x0b, 0x0c, 0x0e, 0x0f, 0x10]
            + Array(0x31...0x35)
        for id in ["osm-carto", "cyclosm", "liberty-topo", "opentopomap"] {
            let shipped = try XCTUnwrap(ShippedPalette.with(id: id))
            let typ = TypSource.parse(try shipped.typText())
            let lines = typ.codes(.line)
            for code in deviceDrawn {
                XCTAssertFalse(lines.contains(code), "\(id) draws line " + String(format: "0x%02x", code))
            }
            XCTAssertTrue(lines.contains(0x16), "\(id) draws the path")
        }
    }

    func testEveryShippedStyleCarriesItsGraphics() throws {
        for shipped in ShippedPalette.all {
            XCTAssertFalse(shipped.graphics.isEmpty, shipped.id)
            let typ = TypSource.parse(try shipped.typText())
            for section in TypSource.parse(shipped.graphics).sections {
                let label = "\(shipped.id) \(section.kind) " + String(format: "0x%02x", section.code)
                let found = typ.sections.filter { $0.kind == section.kind && $0.code == section.code }
                XCTAssertEqual(found.count, 1, label)
                let drawing = try XCTUnwrap(section.dayXpm ?? section.xpm, label)
                XCTAssertEqual(found.first.flatMap { $0.dayXpm ?? $0.xpm }, drawing, label)
            }
        }
    }

    /// Except the path of 3 looks, 2 px as 1 was too faint on a device, and the black track of
    /// OpenTopoMap, 1 px.
    func testTheTranscribedLooksDrawTheReferenceLineWidths() throws {
        let widths: [Int: Int] = [
            0x07: 3, 0x0a: 2, 0x11: 2, 0x16: 1, 0x18: 1, 0x1f: 2, 0x27: 6,
            0x10801: 8, 0x10802: 7, 0x10803: 7, 0x10804: 6
        ]
        for id in ["osm-carto", "cyclosm", "liberty-topo", "opentopomap"] {
            let shipped = try XCTUnwrap(ShippedPalette.with(id: id))
            let typ = TypSource.parse(try shipped.typText())
            for (code, reference) in widths {
                let path = code == 0x16 && ["osm-carto", "opentopomap", "liberty-topo"].contains(id)
                let width = path ? 2 : code == 0x0a && id == "opentopomap" ? 1 : reference
                let section = try XCTUnwrap(typ.sections.first { $0.kind == .line && $0.code == code })
                let lines = section.lines.map { typ.lines[$0] }
                func value(_ key: String) -> Int? {
                    lines.first { TypSyntax.sets(key, $0) }.flatMap { TypSyntax.entry(of: $0) }.flatMap {
                        Int($0.value)
                    }
                }
                let drawn = value("LineWidth").map { $0 + 2 * (value("BorderWidth") ?? 0) } ?? section.picture?.height
                XCTAssertEqual(drawn, width, "\(id) line " + String(format: "0x%02x", code))
            }
        }
    }

    func testAnAreaTheOriginalDoesNotDrawIsClear() throws {
        let liberty = try XCTUnwrap(ShippedPalette.with(id: "liberty-topo"))
        let typ = TypSource.parse(try liberty.typText())
        let residential = try XCTUnwrap(typ.sections.first { $0.kind == .polygon && $0.code == 0x10 })
        XCTAssertTrue(residential.patternIsBlank)
    }

    /// A town hall is typed by its amenity, an area that is clear in the originals.
    func testABuildingAnotherRuleClaimsIsDrawnAsTheBuildingInEveryLook() throws {
        for shipped in ShippedPalette.all {
            let typ = TypSource.parse(try shipped.typText())
            func drawing(_ code: Int) throws -> [String] {
                let section = try XCTUnwrap(typ.sections.first { $0.kind == .polygon && $0.code == code }, shipped.id)
                return section.lines.map { typ.lines[$0] }.filter {
                    !TypSyntax.sets("Type", $0) && !TypSyntax.sets("String", $0) && !$0.hasPrefix(";")
                }
            }
            XCTAssertEqual(try drawing(ClaimedBuildingPass.code), try drawing(0x13), shipped.id)
            let level = Dictionary(typ.drawOrder.map { ($0.code, $0.level) }, uniquingKeysWith: { a, _ in a })
            XCTAssertNotNil(level[0x13], shipped.id)
            XCTAssertEqual(level[ClaimedBuildingPass.code], level[0x13], shipped.id)
        }
    }

    /// A clear line may have a label, as a valley in OpenTopoMap.
    func testEveryClearSectionSaysWhetherItIsLabelled() throws {
        for shipped in ShippedPalette.all {
            let typ = TypSource.parse(try shipped.typText())
            for section in typ.sections where section.patternIsBlank {
                let label = "\(shipped.id) \(section.kind) " + String(format: "0x%02x", section.code)
                let style = try XCTUnwrap(section.fontStyle, label)
                if section.kind != .line {
                    XCTAssertTrue(style.lowercased().hasPrefix("nolabel"), label)
                }
            }
        }
    }

    /// The device has its own icon for a number, as a temple for every attraction.
    func testEveryNamedPointHasASectionInEveryLook() throws {
        let marks = Set(MapMark.all.filter { $0.tag == KmapTag.repair }.map { TypeNames.key($0.kind, $0.code) })
        let named = TypeNames.all.keys.filter {
            $0.hasPrefix(MapElementKind.point.rawValue + " ") && !marks.contains($0)
        }
        XCTAssertFalse(named.isEmpty)
        for shipped in ShippedPalette.all {
            let typ = TypSource.parse(try shipped.typText())
            let drawn = Set(typ.sections.filter { $0.kind == .point }.map { TypeNames.key(.point, $0.code) })
            for key in named.sorted() {
                XCTAssertTrue(drawn.contains(key), "\(shipped.id) has no section for \(key)")
            }
        }
    }

    /// The build would move its mark to another number.
    func testAShippedStyleDrawsNothingElseOnTheNumberOfAMark() throws {
        for shipped in ShippedPalette.all {
            let typ = TypSource.parse(try shipped.typText())
            for mark in MapMark.all {
                let isTaken = typ.section(mark.kind, mark.code) != nil && !mark.isDrawn(in: typ)
                XCTAssertFalse(isTaken, "\(shipped.id): \(mark.what)")
            }
        }
    }

    /// The land is 1 grey at night in every look.
    func testNoIconVanishesIntoTheNightLand() throws {
        for shipped in ShippedPalette.all {
            let typ = TypSource.parse(try shipped.typText())
            let land = try XCTUnwrap(typ.section(.polygon, 0x27)?.xpm?.colours.last ?? nil, shipped.id)
            for section in typ.sections where section.kind == .point {
                guard let ink = section.nightXpm?.dominantColour else { continue }
                XCTAssertNotEqual(
                    ink.uppercased(),
                    land.uppercased(),
                    "\(shipped.id) point 0x\(String(section.code, radix: 16)) is drawn in the night land's colour"
                )
            }
        }
    }

    func testANewProfileStartsWithCarto() {
        XCTAssertEqual(Settings.default.defaultStyleID, "osm-carto")
        XCTAssertNotNil(ShippedPalette.with(id: Settings.default.defaultStyleID))
    }

    func testTheShippedTypCacheAnswersOnlyTheSameInputs() throws {
        let carto = try XCTUnwrap(ShippedPalette.with(id: "osm-carto"))
        let first = try carto.typText()
        XCTAssertEqual(try carto.typText(), first)

        let other = ShippedPalette(
            id: carto.id,
            name: carto.name,
            summary: carto.summary,
            familyID: carto.familyID,
            palette: "name Other\npoly 0x4b 1 #000000  Background",
            points: "",
            graphics: ""
        )
        let changed = try other.typText()
        XCTAssertNotEqual(changed, first)
        XCTAssertEqual(try carto.typText(), first, "the real one is made again")
    }

    /// On 1 level the order of 2 equal outlines is random.
    func testEveryFloorSitsUnderItsPatterns() throws {
        let floors: [(floor: Int, over: [Int])] = [(0x59, [0x50, 0x57, 0x58]), (0x5b, [0x4f])]
        for shipped in ShippedPalette.all {
            let palette = try StylePalette.read(shipped.palette)
            let level = Dictionary(palette.polygons.map { ($0.code, $0.level) }, uniquingKeysWith: { a, _ in a })
            for (floor, over) in floors {
                guard let under = level[floor] else { continue }
                for code in over {
                    guard let above = level[code] else { continue }
                    XCTAssertLessThan(
                        under,
                        above,
                        "\(shipped.id) " + String(format: "0x%02x under 0x%02x", floor, code)
                    )
                }
            }
        }
    }

    /// A build lays the woods over the tints of settlements.
    func testWhatALookDrawsOverItsWoodsStaysOverThemInABuild() throws {
        let woods = Set(GroundLayers.woods)
        let moved = woods.union(GroundLayers.tints).union(GroundLayers.openCovers)
        for shipped in ShippedPalette.all {
            let text = try shipped.typText()
            let before = Dictionary(
                TypSource.parse(text).drawOrder.map { ($0.code, $0.level) },
                uniquingKeysWith: { a, _ in a }
            )
            var lines = text.components(separatedBy: "\n")
            _ = DrawOrderLayers.layWoodsOverTints(
                &lines,
                tints: GroundLayers.tints,
                woods: GroundLayers.woods,
                covers: GroundLayers.openCovers
            )
            let after = Dictionary(
                TypSource.parse(lines.joined(separator: "\n")).drawOrder.map { ($0.code, $0.level) },
                uniquingKeysWith: { a, _ in a }
            )
            guard let woodsBefore = before.filter({ woods.contains($0.key) }).values.max(),
                let woodsAfter = after.filter({ woods.contains($0.key) }).values.max()
            else { continue }
            for (code, level) in before where level > woodsBefore && !moved.contains(code) {
                XCTAssertGreaterThan(
                    after[code] ?? 0,
                    woodsAfter,
                    "\(shipped.id) " + String(format: "0x%02x", code) + " goes under the woods in a build"
                )
            }
        }
    }

    /// With the small patches of the originals: a quarry, greenhouses.
    func testWhatTheReferenceDrawsOverWoodsStaysOverThemInABuild() throws {
        let over = [0x54, 0x56, 0x0d, 0x1a, 0x15, 0x1d, 0x29, 0x17, 0x19]
        for shipped in ShippedPalette.all {
            let text = try shipped.typText()
            let drawn = Set(
                TypSource.parse(text).sections.filter { $0.kind == .polygon && !$0.patternIsBlank }.map(\.code)
            )
            var lines = text.components(separatedBy: "\n")
            _ = DrawOrderLayers.layWoodsOverTints(
                &lines,
                tints: GroundLayers.tints,
                woods: GroundLayers.woods,
                covers: GroundLayers.openCovers
            )
            let after = Dictionary(
                TypSource.parse(lines.joined(separator: "\n")).drawOrder.map { ($0.code, $0.level) },
                uniquingKeysWith: { a, _ in a }
            )
            let woods = GroundLayers.forest.compactMap { after[$0] }.max() ?? 0
            for code in over where drawn.contains(code) {
                XCTAssertGreaterThan(after[code] ?? 0, woods, "\(shipped.id) " + String(format: "0x%02x", code))
            }
        }
    }
}
