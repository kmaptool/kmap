import XCTest

@testable import kmap

final class MapNamesTests: RecipeTestCase {
    func testOneRegionKeepsItsOwnName() {
        let made = recipe([region("continent/small-region", "Small Region")])
        XCTAssertEqual(made.names.regions, "Small Region")
        XCTAssertEqual(made.slug, "continent-small-region")
    }

    func testASetIsSpelledOutUntilItIsTooLongToBe() {
        let a = region("a", "Region A"), b = region("b", "Region B")
        let c = region("c", "Region C"), d = region("d", "Region D")
        XCTAssertEqual(recipe([a, b]).names.regions, "Region A and Region B")
        XCTAssertEqual(recipe([a, b, c]).names.regions, "Region A, Region B and Region C")
        XCTAssertEqual(recipe([a, b, c, d]).names.regions, "Region A, Region B, Region C and 1 more")
    }

    func testAFinishedFileNamesTheMapTheMonthAndTheFamily() {
        // The regions are under Map Info, and the day is in the name of the folder.
        let made = dated(recipe([region("small-region", "Small Region")]))
        XCTAssertEqual(made.names.file(), "kmap-2026.08-6300.img")
        var named = made
        named.productName = "Lorem Ipsum Map"
        XCTAssertEqual(named.names.file(), "lorem-ipsum-map-2026.08-6300.img")
        XCTAssertEqual(named.names.gmap, "lorem-ipsum-map-2026.08-6300.gmap")
        // Signs and spaces in a row make 1 hyphen, and none at either end.
        named.productName = "Lorem (Ipsum) & Co, v.1+!"
        XCTAssertEqual(named.names.file(), "lorem-ipsum-co-v-1-2026.08-6300.img")
        XCTAssertTrue(named.outputFolder.name.contains("_lorem-ipsum-co-v-1_"), named.outputFolder.name)
        named.productName = "a _ b"
        XCTAssertEqual(named.names.file(), "a-b-2026.08-6300.img")
        let set = dated(recipe([region("region-a", "A"), region("region-b", "B"), region("region-c", "C")]))
        XCTAssertEqual(set.names.file(), "kmap-2026.08-6300.img")
    }

    func testEveryPieceOfASplitMapNamesItsPlaceAfterTheFamily() {
        let made = dated(recipe([region("continent/large-region", "Large Region")]))
        XCTAssertEqual(made.names.file(ordinal: 1, of: 3), "kmap-2026.08-6300-p1.img")
        XCTAssertEqual(made.names.file(ordinal: 3, of: 3), "kmap-2026.08-6300-p3.img")
        XCTAssertEqual(made.names.file(ordinal: 1, of: 1), "kmap-2026.08-6300.img")
    }

    func testTheTitleIsTheNameTheMonthAndTheFamily() {
        var made = dated(recipe([region("a", "A"), region("b", "B")]))
        XCTAssertEqual(made.names.title, "kmap 2026.08 6300")
        made.productName = "Lorem Ipsum Map"
        made.familyID = 6311
        XCTAssertEqual(made.names.title, "Lorem Ipsum Map 2026.08 6311")
        XCTAssertEqual(made.names.regions, "A and B")
    }

    func testTheLongestNameKeepsTheTitleInsideGarminsLimit() {
        // mkgmap refuses a description over 50 characters, and only after all tiles are compiled.
        var made = dated(recipe([region("a", "A")]))
        made.productName = String(repeating: "x", count: ProductName.limit)
        made.familyID = FamilyID.range.upperBound
        XCTAssertTrue(ProductName.isValid(made.productName))
        XCTAssertLessThanOrEqual(made.names.title.count, 50)
    }

    func testTheTitleLeavesTheRegionsToMapInfo() {
        let made = dated(
            recipe([
                region("crimean-fed-district", "Crimea"),
                region("south-fed-district", "South"),
                region("north-caucasus-fed-district", "Caucasus")
            ])
        )
        XCTAssertFalse(made.names.title.contains("crimean"), made.names.title)
        XCTAssertTrue(
            MapCredits.lines(for: made).contains(
                "Regions: crimean-fed-district, south-fed-district, north-caucasus-fed-district"
            )
        )
    }

    func testMapInfoNamesEveryRegionThatFitsAndCountsTheRest() {
        XCTAssertEqual(dated(recipe([region("a", "A")])).names.regionsLine, "Region: a")
        let many = dated(recipe((1...20).map { region("region-number-\($0)", "R\($0)") }))
        let line = many.names.regionsLine
        XCTAssertLessThanOrEqual(line.count, MapNames.regionsLineLimit)
        XCTAssertTrue(line.hasPrefix("Regions: region-number-1, region-number-2, "), line)
        XCTAssertTrue(line.hasSuffix(" more"), line)
        let named = line.dropFirst("Regions: ".count).split(separator: ",").count
        XCTAssertTrue(line.hasSuffix(" +\(20 - named) more"), line)
        // The first is whole at any length.
        let long = String(repeating: "very-long-region-", count: 6)
        let alone = dated(recipe([region(long, "L"), region("b", "B")])).names.regionsLine
        XCTAssertEqual(alone, "Regions: \(long) +1 more")
    }

    /// On a card the newer file replaces the older one.
    func testTheSameMapBuiltAgainThatMonthMakesTheSameFileNames() {
        var first = dated(recipe([region("region-a", "Region A")]))
        var again = first
        again.startedOn = first.startedOn.addingTimeInterval(3 * 86_400)
        XCTAssertNotEqual(first.outputFolder.name, again.outputFolder.name, "another day, another folder")
        XCTAssertEqual(first.names.file(), again.names.file())
        XCTAssertEqual(first.names.file(ordinal: 2, of: 3), again.names.file(ordinal: 2, of: 3))
        XCTAssertEqual(first.names.gmap, again.names.gmap)
        again.familyID = first.familyID + 1
        XCTAssertNotEqual(first.names.file(), again.names.file())
        first.productName = "Lorem Ipsum Map"
        XCTAssertNotEqual(first.names.file(), dated(recipe([region("region-a", "Region A")])).names.file())
    }

    func testTheVersionIsTheBuildMonthInHundredths() {
        // As in Garmin's maps, where 25.03 is March 2025. The field is 16-bit.
        let made = dated(recipe([region("region-a", "Region A")]))
        XCTAssertEqual(made.names.version, 2608)
        XCTAssertEqual(made.names.versionLabel, "26.08")
    }

    func testTheBaseCampFolderIsNamedLikeASingleCardFile() {
        let made = dated(recipe([region("region-a", "Region A")]))
        XCTAssertEqual(made.names.gmap, "kmap-2026.08-6300.gmap")
        XCTAssertEqual(made.names.gmap.dropLast(5), made.names.file().dropLast(4))
    }
}
