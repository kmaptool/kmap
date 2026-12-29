import XCTest

@testable import kmap

/// A cell staged outside the coverage would be shaded into the map.
final class DEMCellStagingTests: ReliefTestCase {
    func testOnlyCoverageCellsAreStaged() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034"])
        try plant("VIEW3", ["N44E034", "N45E035", "N50E040"])

        let staged = stage()
        let dir = try XCTUnwrap(staged.first)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()

        XCTAssertEqual(names, ["N44E034.hgt", "N44E035.hgt", "N45E034.hgt", "N45E035.hgt"])

        func source(_ name: String) throws -> String {
            let tile = try Data(contentsOf: dir.appendingPathComponent(name))
            return String(decoding: tile.prefix { $0 != 0 }, as: UTF8.self)
        }
        XCTAssertEqual(try source("N44E034.hgt"), "COP1")
        XCTAssertEqual(try source("N45E035.hgt"), "VIEW3")
    }

    func testNothingStagedMeansNoDEMOption() throws {
        XCTAssertEqual(
            stage(),
            [],
            "an empty cache stages nothing rather than an empty directory"
        )
    }

    /// A link to a tile that does not read, as one of a network drive, gives way to a copy.
    func testATileThatDoesNotReadIsLeftOutAndNamed() throws {
        try plant("COP1", ["N44E034", "N44E035"])
        let locked = Paths.hgtCache.appendingPathComponent("COP1/N44E035.hgt")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path) }
        try XCTSkipIf((try? FileHandle(forReadingFrom: locked)) != nil, "permissions do not hold here")
        let build = context(workRoot: try scratchFolder())
        let staged = try XCTUnwrap(DEMCellStaging(context: build, relief: Relief(build)).stage().first)
        XCTAssertEqual(FolderListing.contents(of: staged).map(\.lastPathComponent), ["N44E034.hgt"])
        XCTAssertTrue(build.log.snapshot().contains { $0.severity == .warn && $0.text.contains("N44E035.hgt") })
    }

    func testTheCellsOfAnEarlierRoundGo() throws {
        try plant("COP1", ["N44E034"])
        let build = context(workRoot: try scratchFolder())
        let stale = build.recipe.workDirectory.appendingPathComponent("dem-cells/N10E010.hgt")
        Folders.ensure(stale.deletingLastPathComponent())
        try FileTools.write(Data("old".utf8), to: stale)
        _ = DEMCellStaging(context: build, relief: Relief(build)).stage()
        XCTAssertFalse(FileTools.exists(stale))
    }

    private func stage(_ sources: String = "copernicus1") -> [URL] {
        let build = context(sources)
        return DEMCellStaging(context: build, relief: Relief(build)).stage()
    }
}
