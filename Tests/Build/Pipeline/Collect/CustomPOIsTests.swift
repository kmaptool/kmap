import XCTest

@testable import kmap

final class CustomPOIsTests: XCTestCase {
    private let region = "test/poi-\(UUID().uuidString.prefix(8))"

    /// Or a receiver shows them as `?`.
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
        XCTAssertEqual(FileTools.contents(of: out), [])
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
    }

    /// Another kmap may have replaced the cached one.
    func testTheExtractTheBuildHoldsIsTheOneRead() throws {
        try extract()
        let out = try scratchFolder(), build = try build(CodePage.utf8)
        let cached = Paths.cachedExtract(forRegion: region)
        _ = ExtractPins(workDirectory: build.recipe.workDirectory).pin([cached])
        FileTools.removeIfPresent(cached)
        try FileTools.write(Data("another extract".utf8), to: cached)
        CustomPOIs(context: build).write(to: out)
        XCTAssertTrue(FileTools.exists(out.appendingPathComponent("\(build.recipe.areaSlug).gpi")))
    }

    private func build(_ codePage: Int) throws -> BuildContext {
        PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.region = Region(id: region, name: "Poi", parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
            $0.codePage = codePage
        }
    }

    private func extract() throws {
        let url = Paths.cachedExtract(forRegion: region)
        Paths.ensure(url.deletingLastPathComponent())
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFWriter.Node(
                id: 1,
                lat: 44.5,
                lon: 33.5,
                tags: [("natural", "spring"), ("name", "\u{420}\u{43e}\u{434}"), ("description", "Water all year")]
            )
        ])
        try writer.finish()
        addTeardownBlock { FileTools.removeIfPresent(url) }
    }
}
