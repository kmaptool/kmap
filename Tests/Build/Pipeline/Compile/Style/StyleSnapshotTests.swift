import XCTest

@testable import kmap

final class StyleSnapshotTests: XCTestCase {
    func testTheRulesOfTheBuildAreACopy() async throws {
        let rules = try scratchFolder()
        try FileTools.write("natural=peak [0x6616 resolution 22]\n", to: rules.appendingPathComponent("points"))
        let build = try build(rules), snapshot = StyleSnapshot(context: build)
        Folders.ensure(build.recipe.workDirectory)
        try await snapshot.prepare()
        XCTAssertEqual(
            try String(contentsOf: snapshot.folder.appendingPathComponent("points"), encoding: .utf8),
            "natural=peak [0x6616 resolution 22]\n"
        )
    }

    /// The split reads them before the compile takes its copy.
    func testTheSharedRulesAreMadeAheadOfTheCopy() async throws {
        try RealMkgmap.install()
        let plain = try XCTUnwrap(StyleCatalog().style(id: "plain"))
        let build = PipelineFixture.context(workRoot: try scratchFolder()) { $0.style = plain }
        let shared = try XCTUnwrap(build.recipe.style.styleDirectory)
        FileTools.removeIfPresent(shared)
        try await StyleSnapshot(context: build).prepareShared()
        XCTAssertTrue(FileTools.exists(shared.appendingPathComponent("points")))
        XCTAssertFalse(FileTools.exists(StyleSnapshot(context: build).folder), "no copy yet")
    }

    func testAFolderThatIsGoneStopsTheBuild() async throws {
        let rules = try scratchFolder().appendingPathComponent("gone")
        do {
            try await StyleSnapshot(context: try build(rules)).prepare()
            XCTFail("prepared rules that are not there")
        } catch {
            guard case BuildError.styleFolderGone = error else { return XCTFail("\(error)") }
        }
    }

    private func build(_ rules: URL) throws -> BuildContext {
        PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.style = MapStyle(
                id: "own",
                name: "Own",
                summary: "",
                origin: .customDirectory(rules),
                styleDirectory: rules,
                typURL: nil,
                familyID: 6300,
                productID: 1
            )
        }
    }
}
