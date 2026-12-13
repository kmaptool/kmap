import XCTest

@testable import kmap

final class BuildOptionsTests: XCTestCase {
    /// Hidden features are the exception: `--hide=` replaces the whole list.
    func testEveryChoiceAProfileCarriesHasAFlagThatMovesIt() {
        // Read off the type: a choice without a flag fails here.
        let covered: Set<String> = [
            "styleID",  // --style
            "contours",  // --contours / --no-contours
            "contourInterval",  // --interval
            "demLayer",  // --dem / --no-dem
            "fixSummits",  // --summits / --no-summits
            "demSources",  // --sources
            "levelsID",  // --levels
            "labelLanguageID",  // --labels
            "codePage",  // --code-page, =auto to hand it back to the region
            "routable",  // --route / --no-route
            "healRoadEnds",  // --repair-ends / --no-repair-ends
            "searchIndex",  // --index / --no-index
            "splitNameIndex",  // --word-index / --no-word-index
            "houseNumbers",  // --house-numbers / --no-house-numbers
            "generateSea",  // --sea / --no-sea
            "zoomPlanID",  // --zoom-plan=<name>
            "descriptions",  // --descriptions[=carrier], =off to turn it back off
            "customPOIs",  // --custom-pois / --no-custom-pois
            "hiddenFeatures",  // --hide=a,b,c, or --hide= for none
            "splitMode",  // --split
            "parts",  // --parts
            "format",  // --format
            "theme",  // --theme
            "shapeOverlap",  // --overlap
            "landOverlap",  // --land-overlap
            "productName"  // --map-name, =<empty> for kmap
        ]
        let carried = Set(Mirror(reflecting: BuildChoices()).children.compactMap(\.label))
        XCTAssertEqual(
            carried.subtracting(covered),
            [],
            "a profile choice with no flag to override it"
        )
        XCTAssertEqual(
            covered.subtracting(carried),
            [],
            "a flag for a choice that no longer exists"
        )
    }

    func testABuildOptionTakesItsValueAfterASpace() {
        let flags = CLIFlags(
            ["--profile", "GPSMap 67", "monaco", "--dem", "--out", "/tmp/x"],
            valued: BuildOptionNames.valued
        )
        XCTAssertEqual(flags.value("profile"), "GPSMap 67")
        XCTAssertEqual(flags.value("out"), "/tmp/x")
        XCTAssertEqual(flags.positionals, ["monaco"])
        XCTAssertTrue(flags.has("dem"))
        XCTAssertFalse(BuildOptionNames.valued.contains("descriptions"), "it stands alone as well")
        XCTAssertTrue(
            BuildOptions(CLIFlags(["--style"], valued: BuildOptionNames.valued)).refused.contains {
                $0.contains("missing value for --style")
            }
        )
    }

    /// An empty `--out` would be the current folder.
    func testAnOptionWithoutItsValueIsRefusedOnce() {
        for name in BuildOptionNames.valued.subtracting(BuildOptionNames.emptyAllowed) {
            for line in [["--\(name)"], ["--\(name)="], ["--\(name)=1", "--\(name)"]] {
                var asked = BuildOptions(CLIFlags(line, valued: BuildOptionNames.valued))
                _ = (asked.number(name, in: 0...9), asked.word(name, among: ["1"]), asked.sources(), asked.codePage())
                _ = (asked.repairRadius(), asked.style(in: StyleCatalog()))
                XCTAssertEqual(asked.refused.first, "missing value for --\(name): --\(name)=<value>", "\(line)")
                if line.count == 1 { XCTAssertEqual(asked.refused.count, 1, "\(asked.refused)") }
            }
        }
        var empty = BuildOptions(CLIFlags(["--descriptions="], valued: BuildOptionNames.valued))
        XCTAssertNil(empty.descriptions())
        XCTAssertEqual(empty.refused, ["missing value for --descriptions: --descriptions=<value>"])
        XCTAssertEqual(BuildOptions(CLIFlags(["--descriptions"])).refused, [], "alone it is the phone line")
        for line in ["--hide=", "--map-name="] {
            var asked = BuildOptions(CLIFlags([line], valued: BuildOptionNames.valued))
            XCTAssertEqual(asked.hidden() ?? [], [])
            XCTAssertEqual(asked.refused, [], line)
        }
    }
}
