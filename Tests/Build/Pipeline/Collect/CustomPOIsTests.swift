import XCTest

@testable import kmap

final class CustomPOIsTests: XCTestCase {
    private let region = "test/poi-\(UUID().uuidString.prefix(8))"

    /// Otherwise a receiver shows them as `?`.
    func testTheLabelsAreInTheCodePageOfTheMap() throws {
        try extract()
        for (page, name) in [(CodePage.cyrillic, Data([0xD0, 0xEE, 0xE4])), (CodePage.utf8, Data("\u{420}".utf8))] {
            let out = try scratchFolder(), build = try build(page)
            CustomPOIs(context: build).write(to: out)
            let file = out.appendingPathComponent("\(build.recipe.areaSlug).gpi")
            XCTAssertNotNil(try Data(contentsOf: file).range(of: name), "\(page)")
        }
    }

    func testWithNoExtractThereIsNoFile() throws {
        let out = try scratchFolder(), build = try build(CodePage.utf8)
        CustomPOIs(context: build).write(to: out)
        XCTAssertEqual(FolderListing.contents(of: out), [])
        XCTAssertEqual(build.log.snapshot().map(\.text), ["no custom POIs for Poi: the extract is not in the cache"])
    }

    /// Another kmap may have replaced the cached one.
    func testTheExtractTheBuildHoldsIsTheOneRead() throws {
        try extract()
        let out = try scratchFolder(), build = try build(CodePage.utf8)
        let cached = Paths.cachedExtract(forRegion: region)
        XCTAssertTrue(ExtractPins(workDirectory: build.recipe.workDirectory).pin(cached))
        FileTools.removeIfPresent(cached)
        try FileTools.write(Data("another extract".utf8), to: cached)
        CustomPOIs(context: build).write(to: out)
        XCTAssertTrue(FileTools.exists(out.appendingPathComponent("\(build.recipe.areaSlug).gpi")))
    }

    func testTheNamesAreInTheOrderOfTheMap() throws {
        try extract([("name:en", "Zop")])
        for (list, name) in [("name:en,name", "Zop"), ("name,name:en", "\u{420}\u{43e}\u{434}")] {
            let out = try scratchFolder(), build = try build(CodePage.utf8) { $0.nameTagList = list }
            CustomPOIs(context: build).write(to: out)
            let file = out.appendingPathComponent("\(build.recipe.areaSlug).gpi")
            XCTAssertNotNil(try Data(contentsOf: file).range(of: Data(name.utf8)), name)
        }
    }

    /// A map with labels in Russian has Russian descriptions.
    func testTheDescriptionsAreInTheLanguageOfTheMap() throws {
        try extract([("description:ru", "\u{412}\u{43e}\u{434}\u{430}")])
        let water = Data([0xC2, 0xEE, 0xE4, 0xE0])
        for (language, isRussian) in [(LabelLanguage.russian, true), (.english, false)] {
            let out = try scratchFolder()
            let build = try build(CodePage.cyrillic) { $0.nameTagList = language.tagList }
            CustomPOIs(context: build).write(to: out)
            let file = try Data(contentsOf: out.appendingPathComponent("\(build.recipe.areaSlug).gpi"))
            XCTAssertEqual(build.recipe.speaksRussian, isRussian)
            XCTAssertEqual(file.range(of: water) != nil, isRussian, language.tagList)
        }
    }

    func testAKindHiddenOnTheMapIsLeftOut() throws {
        try extract()
        let out = try scratchFolder(), build = try build(CodePage.utf8) { $0.hidden = ["natural-spring"] }
        CustomPOIs(context: build).write(to: out)
        XCTAssertEqual(FolderListing.contents(of: out), [])
    }

    func testAStopLeavesNoFile() throws {
        try extract()
        let out = try scratchFolder(), build = try build(CodePage.utf8)
        build.control.cancel()
        CustomPOIs(context: build).write(to: out)
        XCTAssertEqual(FolderListing.contents(of: out), [])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("the build was stopped") })
    }

    private func build(_ codePage: Int, _ change: (inout BuildRecipe) -> Void = { _ in }) throws -> BuildContext {
        PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.region = Region(id: region, name: "Poi", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
            $0.codePage = codePage
            change(&$0)
        }
    }

    private func extract(_ names: [(String, String)] = []) throws {
        let url = Paths.cachedExtract(forRegion: region)
        Folders.ensure(url.deletingLastPathComponent())
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(
                id: 1,
                lat: 44.5,
                lon: 33.5,
                tags: [("natural", "spring"), ("name", "\u{420}\u{43e}\u{434}"), ("description", "Water all year")]
                    + names
            )
        ])
        try writer.finish()
        addTeardownBlock { FileTools.removeIfPresent(url) }
    }

    func testARegionWithoutAnExtractIsSaidToBeLeftOut() throws {
        try extract()
        let out = try scratchFolder(),
            other = Region(
                id: region + "-other",
                name: "Other",
                parentID: nil,
                pbfURL: nil,
                bbox: .empty,
                boxes: []
            )
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.region = Region(id: region, name: "Poi", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
            $0.extraRegions = [other]
        }
        CustomPOIs(context: build).write(to: out)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("no custom POIs for Other") })
        XCTAssertEqual(FolderListing.contents(of: out).count, 1)
    }
}
