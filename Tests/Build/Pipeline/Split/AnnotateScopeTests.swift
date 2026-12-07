import XCTest

@testable import kmap

final class AnnotateScopeTests: XCTestCase {
    func testOnlyTheFirstRegionFoldsTheContoursIn() {
        let recipe = PipelineFixture.recipe(regions: 2) {
            $0.codePage = CodePage.utf8
            $0.contours = true
        }
        XCTAssertTrue(AnnotateScope(recipe: recipe).covers(region: 0))
        XCTAssertFalse(AnnotateScope(recipe: recipe).covers(region: 1), "nothing to do: no share of the bar")
    }

    func testAFeatureRunsThePassOverEveryRegion() {
        let recipe = PipelineFixture.recipe(regions: 2) {
            $0.codePage = CodePage.utf8
            $0.contours = false
            $0.descriptions = .street
        }
        XCTAssertTrue(AnnotateScope(recipe: recipe).covers(region: 1))
    }

    func testACodePageCleansEveryRegionsLabels() {
        let recipe = PipelineFixture.recipe(regions: 2) { $0.contours = false }
        XCTAssertTrue(AnnotateScope(recipe: recipe).covers(region: 1))
    }

    func testAPaletteWithTheIconMarksTheEndsOfViaFerratas() throws {
        let typ = try scratchFolder().appendingPathComponent("palette.txt")
        try FileTools.write(
            """
            [_point]
            Type=0x66
            SubType=0x0a
            Xpm="1 1 1 1"
            "! c #303030"
            "!"
            [end]

            """,
            to: typ
        )
        XCTAssertTrue(scope(typ: typ).marksFerrataEnds)
        XCTAssertFalse(scope(typ: nil).marksFerrataEnds, "no picture and no rule aimed at it")
    }

    func testARuleAimedAtAnotherNumberMarksThemToo() throws {
        let rules = try scratchFolder()
        try FileTools.write(
            FerrataEndPass.head + "0x2f01] " + RuleReassignment.mark + "0x660a\n",
            to: rules.appendingPathComponent("points")
        )
        XCTAssertTrue(scope(rules: rules).marksFerrataEnds)
    }

    func testTheAnswerIsReadOnceForEveryCopy() throws {
        let rules = try scratchFolder(), points = rules.appendingPathComponent("points")
        try FileTools.write(FerrataEndPass.head + "0x2f01] " + RuleReassignment.mark + "0x660a\n", to: points)
        let first = scope(rules: rules), copy = first
        XCTAssertTrue(first.marksFerrataEnds)
        try FileTools.write("", to: points)
        XCTAssertTrue(copy.marksFerrataEnds, "the copy shares the answer")
        XCTAssertFalse(scope(rules: rules).marksFerrataEnds, "a new scope reads again")
    }

    private func scope(typ: URL? = nil, rules: URL? = nil) -> AnnotateScope {
        AnnotateScope(
            recipe: PipelineFixture.recipe {
                $0.style = MapStyle(
                    id: "test",
                    name: "Test",
                    summary: "",
                    origin: .builtin,
                    styleDirectory: rules,
                    typURL: typ,
                    familyID: 6300,
                    productID: 1
                )
            }
        )
    }
}
