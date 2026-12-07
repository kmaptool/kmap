import XCTest

@testable import kmap

final class BuildTypTests: XCTestCase {
    func testAStyleWithoutATYPHasNoneToPrepare() throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        XCTAssertNil(BuildTyp(context: build).prepare())
    }

    /// The types it had to move are kept for the rules.
    func testATYPIsCopiedForTheBuildAndTheOriginalLeftAlone() throws {
        let original = try scratchFolder().appendingPathComponent("borrowed.txt")
        try FileTools.write(TypFixture.source, to: original)
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.style = MapStyle(
                id: "typ:borrowed",
                name: "Borrowed",
                summary: "",
                origin: .builtin,
                styleDirectory: nil,
                typURL: original,
                familyID: 6300,
                productID: 1
            )
        }

        let typ = try XCTUnwrap(BuildTyp(context: build).prepare())

        XCTAssertEqual(try String(contentsOf: original, encoding: .utf8), TypFixture.source)
        XCTAssertNotEqual(typ.url.standardizedFileURL, original.standardizedFileURL)
        let scratch = build.recipe.workDirectory.appendingPathComponent("typ", isDirectory: true).standardizedFileURL
            .path
        XCTAssertTrue(typ.url.standardizedFileURL.path.hasPrefix(scratch), typ.url.path)
        XCTAssertTrue(FileTools.exists(typ.url))
        for added in typ.added {
            XCTAssertTrue(build.log.snapshot().contains { $0.text == "added to the TYP for this build: \(added)" })
        }
    }
}
