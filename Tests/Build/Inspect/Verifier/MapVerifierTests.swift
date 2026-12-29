import XCTest

@testable import kmap

/// Faults of a map that installs without an error: a tile without a subfile, no routing graph, a
/// TYP of another family.
final class MapVerifierTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-verify-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func body(_ n: Int = 64) -> [UInt8] { [UInt8](repeating: 1, count: n) }

    private func map(
        _ files: [(name: String, ext: String, body: [UInt8])],
        signature: Bool = true
    ) throws -> MapReport {
        MapVerifier.verify(
            try ImgFixture.container(
                files,
                into: directory,
                signature: signature
            )
        )
    }

    private func detail(_ report: MapReport, _ label: String) -> String? {
        report.findings.first { $0.label == label }?.detail
    }

    private func level(_ report: MapReport, _ label: String) -> MapFindingLevel? {
        report.findings.first { $0.label == label }?.level
    }

    /// 1 routable tile with elevation, a search index and a TYP of the same family.
    private func wholeMap() -> [(name: String, ext: String, body: [UInt8])] {
        [
            ("63240001", "TRE", body()), ("63240001", "RGN", body()),
            ("63240001", "LBL", body()), ("63240001", "NET", body()),
            ("63240001", "NOD", body()), ("63240001", "DEM", body()),
            ("00006324", "MDR", body()), ("00006324", "SRT", body()),
            ("MAKEGMAP", "MPS", ImgFixture.listBody(family: 6324, product: 1)),
            ("MAPSTYLE", "TYP", ImgFixture.typBody(family: 6324, product: 1))
        ]
    }

    // MARK: A map that is fine

    func testAWholeMapPassesWithNothingToReport() throws {
        let report = try map(wholeMap())
        XCTAssertFalse(report.failed)
        XCTAssertFalse(report.warned)
        XCTAssertEqual(level(report, "tiles"), .ok)
        XCTAssertEqual(level(report, "routing"), .ok)
        XCTAssertEqual(level(report, "DEM layer"), .ok)
        XCTAssertEqual(level(report, "search index"), .ok)
        XCTAssertEqual(level(report, "TYP"), .ok)
    }

    // MARK: Things that make it useless

    func testAFileThatIsNotThereFailsAndStopsThere() {
        let report = MapVerifier.verify(directory.appendingPathComponent("absent.img"))
        XCTAssertTrue(report.failed)
        XCTAssertEqual(report.findings.count, 1)
        XCTAssertEqual(detail(report, "file"), "not found")
    }

    func testSomethingThatIsNotAGarminMapFailsOnTheContainer() throws {
        let report = try map(wholeMap(), signature: false)
        XCTAssertTrue(report.failed)
        XCTAssertEqual(level(report, "container"), .fail)
        // Nothing more is reported of a file that does not open.
        XCTAssertNil(level(report, "tiles"))
    }

    func testAMapWithNoTilesAtAllFails() throws {
        let report = try map([("00006324", "MDR", body())])
        XCTAssertTrue(report.failed)
        XCTAssertEqual(detail(report, "tiles"), "no map tiles — this map draws nothing")
    }

    func testATileMissingWhatDrawsItFails() throws {
        let report = try map([
            ("63240001", "TRE", body()), ("63240001", "RGN", body()),
            ("63240001", "LBL", body()),
            ("63240002", "TRE", body()), ("63240002", "RGN", body())
        ])
        XCTAssertTrue(report.failed)
        XCTAssertEqual(level(report, "tiles"), .fail)
        XCTAssertTrue(
            detail(report, "tiles")?.contains("1 of 2 incomplete") ?? false,
            detail(report, "tiles") ?? ""
        )
        XCTAssertTrue(detail(report, "tiles")?.contains("63240002") ?? false)
    }

    func testAStyleNumberedForAnotherFamilyIsAFailureNotAWarning() throws {
        // A device ignores a TYP of another family.
        var files = wholeMap()
        files[files.count - 1] = (
            "MAPSTYLE", "TYP",
            ImgFixture.typBody(family: 6308, product: 1)
        )
        let report = try map(files)
        XCTAssertTrue(report.failed)
        XCTAssertEqual(level(report, "TYP"), .fail)
        XCTAssertTrue(
            detail(report, "TYP")?.contains("does not apply the TYP") ?? false,
            detail(report, "TYP") ?? ""
        )
    }

    /// As on many third-party maps.
    func testATileMayBeNumberedAsItsMakerLikes() throws {
        var files = wholeMap()
        files = files.map { ($0.name.replacingOccurrences(of: "6324", with: "7616"), $0.ext, $0.body) }
        XCTAssertEqual(level(try map(files), "TYP"), .ok)
    }

    // MARK: Things worth saying but not fatal

    func testAFamilyThatCannotBeComparedIsAWarning() throws {
        let files = wholeMap().filter { $0.ext != "MPS" }
        XCTAssertEqual(level(try map(files), "TYP"), .ok, "the tiles are numbered by the family")
        let others = files.map { ($0.name.replacingOccurrences(of: "6324", with: "7616"), $0.ext, $0.body) }
        XCTAssertEqual(level(try map(others), "TYP"), .warn)
        // The family is all of the number but its last 4 digits.
        let shorter = ("MAPSTYLE", "TYP", ImgFixture.typBody(family: 632, product: 1))
        XCTAssertEqual(level(try map(files.filter { $0.ext != "TYP" } + [shorter]), "TYP"), .warn)
    }

    func testAMapThatCannotNavigateIsAWarning() throws {
        // A map without routing is valid.
        let report = try map([
            ("63240001", "TRE", body()), ("63240001", "RGN", body()),
            ("63240001", "LBL", body()), ("00006324", "MDR", body()),
            ("MAPSTYLE", "TYP", ImgFixture.typBody(family: 6324, product: 1))
        ])
        XCTAssertFalse(report.failed)
        XCTAssertTrue(report.warned)
        XCTAssertEqual(level(report, "routing"), .warn)
        XCTAssertEqual(level(report, "DEM layer"), .warn)
    }

    func testAMapWithNoSearchIndexIsAWarning() throws {
        var files = wholeMap()
        files.removeAll { $0.ext == "MDR" }
        let report = try map(files)
        XCTAssertEqual(level(report, "search index"), .warn)
        XCTAssertFalse(report.failed)
    }

    func testAnIndexWithoutItsSortTableIsAWarning() throws {
        // The SRT has the sort order of the index. Without it names not in Latin are not found.
        var files = wholeMap()
        files.removeAll { $0.ext == "SRT" }
        let report = try map(files)
        XCTAssertEqual(level(report, "search index"), .warn)
        XCTAssertFalse(report.failed)
    }

    func testAMapWithNoStyleIsAWarningRatherThanAFailure() throws {
        // A device draws its own colours then.
        var files = wholeMap()
        files.removeAll { $0.ext == "TYP" }
        let report = try map(files)
        XCTAssertEqual(level(report, "TYP"), .warn)
        XCTAssertFalse(report.failed)
    }

    func testPartlyRoutableIsReportedWithTheCount() throws {
        let report = try map([
            ("63240001", "TRE", body()), ("63240001", "RGN", body()),
            ("63240001", "LBL", body()), ("63240001", "NET", body()),
            ("63240001", "NOD", body()),
            ("63240002", "TRE", body()), ("63240002", "RGN", body()),
            ("63240002", "LBL", body())
        ])
        XCTAssertEqual(level(report, "routing"), .ok)
        XCTAssertEqual(detail(report, "routing"), "1/2 tile(s) routable")
    }
}
