import XCTest

@testable import kmap

/// What a build is called: on the receiver, in the .img header and on disk.
final class BuildRecipeNamesTests: RecipeTestCase {
    // MARK: What the map is called

    func testOneRegionKeepsItsOwnName() {
        let made = recipe([region("continent/small-region", "Small Region")])
        XCTAssertEqual(made.mapName, "Small Region")
        XCTAssertEqual(made.slug, "continent-small-region")
    }

    func testASetIsSpelledOutUntilItIsTooLongToBe() {
        let a = region("a", "Region A"), b = region("b", "Region B")
        let c = region("c", "Region C"), d = region("d", "Region D")
        XCTAssertEqual(recipe([a, b]).mapName, "Region A and Region B")
        XCTAssertEqual(recipe([a, b, c]).mapName, "Region A, Region B and Region C")
        XCTAssertEqual(recipe([a, b, c, d]).mapName, "Region A, Region B, Region C and 1 more")
    }

    func testTheSlugOfASetNamesTwoAndCountsTheRest() {
        let a = region("continent/region-a", "A"), b = region("continent/region-b", "B")
        let c = region("continent/region-c", "C"), d = region("continent/region-d", "D")
        XCTAssertEqual(recipe([a, b]).slug, "continent-region-a+continent-region-b")
        XCTAssertTrue(recipe([a, b, c]).slug.hasPrefix("continent-region-a+continent-region-b+1-"))
        XCTAssertTrue(recipe([a, b, c, d]).slug.hasPrefix("continent-region-a+continent-region-b+2-"))
        // 2 sets sharing their first 2 and their count share no work or output folder.
        XCTAssertNotEqual(recipe([a, b, c]).slug, recipe([a, b, d]).slug)
        // The name the programs show stays readable.
        XCTAssertEqual(recipe([a, b, c]).areaSlug, "continent-region-a+continent-region-b+1")
        XCTAssertEqual(recipe([a, b, c]).slug, recipe([a, b, c]).slug)
    }

    // MARK: What the finished files are called

    func testAFinishedFileNamesTheMapTheMonthAndTheFamily() {
        // The regions are listed under Map Info, the day in the folder's name.
        let made = dated(recipe([region("small-region", "Small Region")]))
        XCTAssertEqual(made.fileName(), "kmap-2026.08-6300.img")
        var named = made
        named.productName = "Lorem Ipsum Map"
        XCTAssertEqual(named.fileName(), "lorem-ipsum-map-2026.08-6300.img")
        XCTAssertEqual(named.gmapName, "lorem-ipsum-map-2026.08-6300.gmap")
        // Signs and spaces in a row make 1 hyphen, and none at either end.
        named.productName = "Lorem (Ipsum) & Co, v.1+!"
        XCTAssertEqual(named.fileName(), "lorem-ipsum-co-v-1-2026.08-6300.img")
        XCTAssertTrue(named.outputFolderName.contains("_lorem-ipsum-co-v-1_"), named.outputFolderName)
        named.productName = "a _ b"
        XCTAssertEqual(named.fileName(), "a-b-2026.08-6300.img")
        // A set of regions names no region either.
        let set = dated(recipe([region("region-a", "A"), region("region-b", "B"), region("region-c", "C")]))
        XCTAssertEqual(set.fileName(), "kmap-2026.08-6300.img")
    }

    func testTheFolderSaysTheMapsOwnName() {
        var made = dated(recipe([region("small-region", "Small Region")]))
        XCTAssertEqual(made.outputFolderName, "2026-08-21_small-region_borrowed_10m_dem")
        made.productName = "Lorem Ipsum Map"
        XCTAssertEqual(made.outputFolderName, "2026-08-21_small-region_lorem-ipsum-map_borrowed_10m_dem")
    }

    func testEveryPieceOfASplitMapNamesItsPlaceAfterTheFamily() {
        let made = dated(recipe([region("continent/large-region", "Large Region")]))
        XCTAssertEqual(made.fileName(ordinal: 1, of: 3), "kmap-2026.08-6300-p1.img")
        XCTAssertEqual(made.fileName(ordinal: 3, of: 3), "kmap-2026.08-6300-p3.img")
        // A single file carries no part marker at all.
        XCTAssertEqual(made.fileName(ordinal: 1, of: 1), "kmap-2026.08-6300.img")
    }

    func testABuildNeverWritesIntoAnEarlierOnesFolder() {
        // The earlier build's files stay for the user to keep or remove.
        let made = dated(recipe([region("small-region", "Small Region")]))
        let first = made.destinationDirectory
        XCTAssertEqual(made.freeDestination { _ in false }, first)
        let second = made.freeDestination { $0 == first }
        XCTAssertEqual(second.lastPathComponent, made.outputFolderName + "-2")
        let third = made.freeDestination { $0 == first || $0 == second }
        XCTAssertEqual(third.lastPathComponent, made.outputFolderName + "-3")
        XCTAssertEqual(third.deletingLastPathComponent(), first.deletingLastPathComponent())
        // A gap is taken before the next number.
        XCTAssertEqual(made.freeDestination { $0 == first || $0 == third }, second)
    }

    // MARK: What the map says about itself

    func testTheAttributionCarriesOpenStreetMapAndKmapBoth() {
        // The OSM licence must be carried, and the build line names what produced the map.
        let made = dated(recipe([region("a", "A")]))
        let lines = made.copyrightLines
        XCTAssertGreaterThanOrEqual(lines.count, 2, "mkgmap keeps the first line off the device")
        XCTAssertTrue(lines.contains { $0.contains("OpenStreetMap") && $0.contains("ODbL") })
        XCTAssertTrue(
            lines.contains {
                $0.contains("Built by kmap \(Version.number)")
                    && $0.contains("2026-08-21")
            }
        )
    }

    func testTheAttributionIsWrittenInTheAlphabetADeviceCanStore() {
        // Labels are held in a six-bit alphabet: the first character it does not know
        // silently drops the rest of the line.
        var made = dated(recipe([region("a", "A")]))
        made.contours = true
        made.demLayer = true
        made.demSources = "view1,view3"
        for line in made.copyrightLines {
            XCTAssertTrue(line.allSatisfy { $0.isASCII }, line)
            for forbidden in ["·", "—", "–", "©", "\t"] {
                XCTAssertFalse(line.contains(forbidden), "\(line) holds \(forbidden)")
            }
        }
    }

    /// Credit follows the cells the map carries, not the sources the recipe names.
    func testTheCreditNamesTheSourcesTheCellsCameFrom() {
        var made = dated(recipe([region("a", "A")]))
        made.demLayer = true
        made.contours = false
        made.demSources = "gedtm1,copernicus1,copernicus3"
        let covered = made.copyrightLines(demSourcesUsed: ["gedtm1"])
        XCTAssertTrue(covered.contains { $0.hasPrefix("GEDTM30:") })
        XCTAssertFalse(covered.contains { $0.hasPrefix("Copernicus DEM:") }, "named, but no cell came from it")
        XCTAssertTrue(covered.contains("Elevation: gedtm1"))

        let filled = made.copyrightLines(demSourcesUsed: ["gedtm1", "view3"])
        XCTAssertTrue(filled.contains("Elevation: gedtm1 view3"), "a source not named still served cells")

        let none = made.copyrightLines(demSourcesUsed: [])
        XCTAssertTrue(none.contains("Elevation: gedtm1 copernicus1 copernicus3"), "no cells: the recipe's names")
        XCTAssertTrue(none.contains { $0.hasPrefix("Copernicus DEM:") })
    }

    func testFABDEMIsCreditedOnlyWhenTheMapUsesIt() {
        var made = dated(recipe([region("a", "A")]))
        made.demLayer = true
        made.demSources = "fabdem1,copernicus1"
        XCTAssertTrue(made.copyrightLines.contains { $0.hasPrefix("FABDEM:") })
        for line in made.copyrightLines { XCTAssertTrue(line.allSatisfy { $0.isASCII }, line) }
        XCTAssertEqual(
            made.copyrightLines.filter { $0.hasPrefix("Copernicus DEM:") }.count,
            1,
            "FABDEM is made from it"
        )
        made.demSources = "copernicus1,copernicus3"
        XCTAssertFalse(made.copyrightLines.contains { $0.hasPrefix("FABDEM:") })
        XCTAssertEqual(made.copyrightLines.filter { $0.hasPrefix("Copernicus DEM:") }.count, 1, "once for 2 flavors")
        made.demSources = "gedtm1,view3"
        XCTAssertTrue(made.copyrightLines.contains { $0.hasPrefix("GEDTM30:") })
        XCTAssertFalse(made.copyrightLines.contains { $0.hasPrefix("Copernicus DEM:") })
        made.demSources = "fabdem1"
        made.contours = false
        made.demLayer = false
        XCTAssertFalse(made.copyrightLines.contains { $0.hasPrefix("FABDEM:") })
    }

    func testTheElevationLineOnlyAppearsWhenThereIsElevation() {
        var made = dated(recipe([region("a", "A")]))
        made.contours = false
        made.demLayer = false
        XCTAssertFalse(made.copyrightLines.contains { $0.hasPrefix("Elevation:") })
        made.demLayer = true
        XCTAssertTrue(made.copyrightLines.contains { $0.hasPrefix("Elevation:") })
    }

    // MARK: What the receiver lists the map as

    func testTheTitleIsTheNameTheMonthAndTheFamily() {
        // A receiver lists the map by its family name and leads its card with the img
        // description: the same words in either place.
        var made = dated(recipe([region("a", "A"), region("b", "B")]))
        XCTAssertEqual(made.deviceTitle, "kmap 2026.08 6300")
        XCTAssertEqual(made.headerDescription, made.deviceTitle)
        XCTAssertEqual(made.familyName, made.deviceTitle)
        XCTAssertEqual(made.seriesName, made.deviceTitle)
        made.productName = "Lorem Ipsum Map"
        made.familyID = 6311
        XCTAssertEqual(made.deviceTitle, "Lorem Ipsum Map 2026.08 6311")
        // The region names stay in `mapName` for the interface.
        XCTAssertEqual(made.mapName, "A and B")
    }

    func testTheLongestNameKeepsTheTitleInsideGarminsLimit() {
        // mkgmap rejects a description past 50 characters, and only once every tile is
        // compiled.
        var made = dated(recipe([region("a", "A")]))
        made.productName = String(repeating: "x", count: BuildRecipe.productNameLimit)
        made.familyID = BuildRecipe.familyIDRange.upperBound
        XCTAssertTrue(BuildRecipe.isProductName(made.productName))
        XCTAssertLessThanOrEqual(made.headerDescription.count, BuildRecipe.headerDescriptionLimit)
    }

    func testAMapNameIsPrintableASCIIWithinTheLimit() {
        // mkgmap writes the header in ASCII: a transliteration could run past the limit.
        for name in ["", "Lorem Ipsum Map", "A", "Map (2), v.1 & more", String(repeating: "x", count: 30)] {
            XCTAssertTrue(BuildRecipe.isProductName(name), name)
        }
        for name in [
            String(repeating: "x", count: 31), "Карта", "café", " Map", "Map ", "---", "Map\tname", " ",
            // Quoting on a Windows command line, or a terminal acting on it.
            "Map \"x\"", "a\\b", "50%", "a$b", "Map\u{1B}[31m"
        ] {
            XCTAssertFalse(BuildRecipe.isProductName(name), name)
        }
    }

    func testARefusalSaysTheLimitAndNeverRepeatsWhatWasTyped() throws {
        let poem = String(repeating: "Lorem ipsum dolor sit amet ", count: 20)
        let long = try XCTUnwrap(BuildRecipe.productNameRefusal(poem))
        XCTAssertTrue(long.contains("is \(poem.count) characters long"), long)
        XCTAssertTrue(long.contains("the limit is \(BuildRecipe.productNameLimit)"), long)
        XCTAssertFalse(long.contains("Lorem"), long)
        let escape = try XCTUnwrap(BuildRecipe.productNameRefusal("Map\u{1B}[31m"))
        XCTAssertTrue(escape.contains("U+001B"), escape)
        XCTAssertFalse(escape.contains("\u{1B}"), escape)
        // 1 code, however many marks a character carries.
        let marks = try XCTUnwrap(
            BuildRecipe.productNameRefusal("a" + String(repeating: "\u{0301}", count: 10_000))
        )
        XCTAssertLessThan(marks.count, 200, marks)
        XCTAssertEqual(BuildRecipe.productNameRefusal("---"), "needs a letter or a digit")
        XCTAssertNil(BuildRecipe.productNameRefusal("Lorem Ipsum Map"))
    }

    func testTheTitleLeavesTheRegionsToMapInfo() {
        let made = dated(
            recipe([
                region("crimean-fed-district", "Crimea"),
                region("south-fed-district", "South"),
                region("north-caucasus-fed-district", "Caucasus")
            ])
        )
        XCTAssertFalse(made.deviceTitle.contains("crimean"), made.deviceTitle)
        XCTAssertTrue(
            made.copyrightLines.contains(
                "Regions: crimean-fed-district, south-fed-district, north-caucasus-fed-district"
            )
        )
    }

    func testMapInfoNamesEveryRegionThatFitsAndCountsTheRest() {
        XCTAssertEqual(dated(recipe([region("a", "A")])).regionsLine, "Region: a")
        let many = dated(recipe((1...20).map { region("region-number-\($0)", "R\($0)") }))
        let line = many.regionsLine
        XCTAssertLessThanOrEqual(line.count, BuildRecipe.regionsLineLimit)
        XCTAssertTrue(line.hasPrefix("Regions: region-number-1, region-number-2, "), line)
        XCTAssertTrue(line.hasSuffix(" more"), line)
        let named = line.dropFirst("Regions: ".count).split(separator: ",").count
        XCTAssertTrue(line.hasSuffix(" +\(20 - named) more"), line)
        // The first is named whole, however long.
        let long = String(repeating: "very-long-region-", count: 6)
        let alone = dated(recipe([region(long, "L"), region("b", "B")])).regionsLine
        XCTAssertEqual(alone, "Regions: \(long) +1 more")
    }

    // MARK: A build again

    /// A card holds 1 file of a map: the same map built again that month has the same
    /// file names, whatever the day, so the newer file takes the older one's place.
    func testTheSameMapBuiltAgainThatMonthMakesTheSameFileNames() {
        var first = dated(recipe([region("region-a", "Region A")]))
        var again = first
        again.startedOn = first.startedOn.addingTimeInterval(3 * 86_400)
        XCTAssertNotEqual(first.outputFolderName, again.outputFolderName, "another day, another folder")
        XCTAssertEqual(first.fileName(), again.fileName())
        XCTAssertEqual(first.fileName(ordinal: 2, of: 3), again.fileName(ordinal: 2, of: 3))
        XCTAssertEqual(first.gmapName, again.gmapName)
        // Another name or family id is another map.
        again.familyID = first.familyID + 1
        XCTAssertNotEqual(first.fileName(), again.fileName())
        first.productName = "Lorem Ipsum Map"
        XCTAssertNotEqual(first.fileName(), dated(recipe([region("region-a", "Region A")])).fileName())
    }

    func testTheVersionIsTheBuildMonthInHundredths() {
        // Garmin's own products count 25.03 for March 2025; the field is 16-bit.
        let made = dated(recipe([region("region-a", "Region A")]))
        XCTAssertEqual(made.productVersion, 2608)
        XCTAssertEqual(made.productVersionLabel, "26.08")
    }

    func testTheBaseCampFolderIsNamedLikeASingleCardFile() {
        let made = dated(recipe([region("region-a", "Region A")]))
        XCTAssertEqual(made.gmapName, "kmap-2026.08-6300.gmap")
        XCTAssertEqual(made.gmapName.dropLast(5), made.fileName().dropLast(4))
    }
}
