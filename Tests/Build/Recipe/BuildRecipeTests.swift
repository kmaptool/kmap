import XCTest

@testable import kmap

final class BuildRecipeTests: RecipeTestCase {
    func testTheTileIdsStartWhereTheFamilyIdSaysTheyDo() {
        // Tile numbers are family x 10000 + n.
        var made = recipe([region("a", "A")])
        made.familyID = 6300
        XCTAssertEqual(made.mapIDBase, 63000001)
        made.familyID = 6301
        XCTAssertEqual(made.mapIDBase, 63010001)
        // The number before the first tile. It must be numeric, or mkgmap puts "ovm_" before it and
        // the combiner of gmapsupp drops it.
        XCTAssertEqual(made.overviewMapID, 63010000)
        XCTAssertLessThan(made.overviewMapID, made.mapIDBase)
    }

    func testTheCoverageIsEveryRegionsGroundTogether() {
        // For the elevation and the contours of every region of a set.
        let a = region("a", "A", box: BBox(minLon: 5, minLat: 49, maxLon: 6, maxLat: 50))
        let b = region("b", "B", box: BBox(minLon: 8, minLat: 47, maxLon: 9, maxLat: 48))
        XCTAssertEqual(
            recipe([a, b]).coverage,
            BBox(minLon: 5, minLat: 47, maxLon: 9, maxLat: 50)
        )
    }

    func testARegionWithNoOutlineDoesNotDragTheCoverageToInfinity() {
        let a = region("a", "A", box: BBox(minLon: 5, minLat: 49, maxLon: 6, maxLat: 50))
        let empty = region("b", "B")
        XCTAssertEqual(
            recipe([a, empty]).coverage,
            BBox(minLon: 5, minLat: 49, maxLon: 6, maxLat: 50)
        )
    }

    func testElevationIsNeededForEitherPurpose() {
        var made = recipe([region("a", "A")])
        made.contours = false; made.demLayer = false
        XCTAssertFalse(made.needsElevationData)
        made.contours = true
        XCTAssertTrue(made.needsElevationData)
        made.contours = false; made.demLayer = true
        XCTAssertTrue(made.needsElevationData)
    }

    func testRoadsAreRepairedBlindOnlyWithNoElevationAtAll() {
        var made = recipe([region("a", "A")])
        made.routable = true; made.healRoadEnds = true
        made.contours = false; made.demLayer = false
        XCTAssertTrue(made.repairsRoadsBlind)
        made.contours = true
        XCTAssertFalse(made.repairsRoadsBlind)
        made.contours = false; made.healRoadEnds = false
        XCTAssertFalse(made.repairsRoadsBlind)
        made.healRoadEnds = true; made.routable = false
        XCTAssertFalse(made.repairsRoadsBlind)
    }

    func testACyrillicMapWithLocalLabelsFallsBackRatherThanPrintingQuestionMarks() {
        // mkgmap writes `?` for a character outside the code page, so with 1251 the Russian name is
        // first.
        var made = recipe([region("border-region", "Border Region")])
        made.codePage = 1251
        made.nameTagList = ""
        XCTAssertEqual(made.effectiveNameTagList, "name:ru,name,int_name,name:en")
    }

    func testAChosenLabelLanguagePassesThroughUntouched() {
        var made = recipe([region("a", "A")])
        made.codePage = 1251
        made.nameTagList = LabelLanguage.english.tagList
        XCTAssertEqual(made.effectiveNameTagList, "name:en,int_name,name")
    }

    func testAWesternMapWithLocalLabelsIsLeftAlone() {
        // With 1252 no order of tags helps, and English first would rename the whole map.
        var made = recipe([region("continent/large-region", "Large Region")])
        made.codePage = 1252
        made.nameTagList = ""
        XCTAssertEqual(made.effectiveNameTagList, "")
    }

    func testTheSlugOfASetNamesTwoAndCountsTheRest() {
        let a = region("continent/region-a", "A"), b = region("continent/region-b", "B")
        let c = region("continent/region-c", "C"), d = region("continent/region-d", "D")
        XCTAssertEqual(recipe([a, b]).slug, "continent-region-a+continent-region-b")
        XCTAssertTrue(recipe([a, b, c]).slug.hasPrefix("continent-region-a+continent-region-b+1-"))
        XCTAssertTrue(recipe([a, b, c, d]).slug.hasPrefix("continent-region-a+continent-region-b+2-"))
        // 2 sets with the same first 2 and the same count have different folders.
        XCTAssertNotEqual(recipe([a, b, c]).slug, recipe([a, b, d]).slug)
        // The name shown by the programs stays readable.
        XCTAssertEqual(recipe([a, b, c]).areaSlug, "continent-region-a+continent-region-b+1")
        XCTAssertEqual(recipe([a, b, c]).slug, recipe([a, b, c]).slug)
    }
}
