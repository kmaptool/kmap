import XCTest

@testable import kmap

final class RecoverRequestTests: XCTestCase {
    private func request(
        _ map: String = "a.img",
        extracts: [String] = [],
        more: Bool = false,
        out: String? = nil,
        sheet: String? = nil
    ) -> RecoverRequest {
        RecoverRequest(
            path: map,
            extracts: extracts.map(PathText.expand),
            downloadsMore: more,
            out: out,
            sheet: sheet
        )
    }

    func testAnOutputNeedsAFileInAFolder() throws {
        let folder = try scratchFolder().path
        XCTAssertNil(request(out: folder + "/s.txt", sheet: folder + "/sheet.txt").refusal())
        let why = "recover: " + t("%@ is a folder — name a file in it", PathText.display(PathText.expand(folder)))
        XCTAssertEqual(request(out: folder).refusal(), why)
        XCTAssertEqual(request(sheet: folder).refusal(), why)
        let absent = PathText.display(PathText.expand(folder + "/no"))
        XCTAssertEqual(request(sheet: folder + "/no/s.txt").refusal(), "folder not found: \(absent)")
    }

    /// Without --extract the cached extracts are the input.
    func testACachedExtractIsNotWrittenOver() throws {
        let extract = Paths.pbfCache.appendingPathComponent("\(UUID().uuidString).osm.pbf")
        try FileManager.default.createDirectory(at: Paths.pbfCache, withIntermediateDirectories: true)
        try FileTools.write("extract", to: extract)
        addTeardownBlock { FileTools.removeIfPresent(extract) }
        let why = "recover: the output file is the input file — name another file"
        XCTAssertEqual(request(out: extract.path).refusal(), why)
        XCTAssertEqual(request(sheet: extract.path).refusal(), why)
    }

    /// The second would overwrite the first.
    func testTheStyleAndTheSheetAre2Files() throws {
        let file = try scratchFolder().path + "/s.txt"
        XCTAssertEqual(request(out: file, sheet: file).refusal(), "recover: 2 outputs are the same file")
        XCTAssertEqual(
            request(sheet: file).overwriting(PathText.expand(file)),
            "recover: 2 outputs are the same file",
            "the library's own"
        )
        XCTAssertNil(request(sheet: file).overwriting(nil))
    }

    func testMoreDoesNotGoWithNamedExtracts() {
        XCTAssertNil(request(more: true).refusal())
        XCTAssertEqual(
            request(extracts: ["b.osm.pbf"], more: true).refusal(),
            "--more is used only without --extract"
        )
    }
}
