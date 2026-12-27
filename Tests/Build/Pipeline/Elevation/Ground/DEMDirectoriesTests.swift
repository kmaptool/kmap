import XCTest

@testable import kmap

final class DEMDirectoriesTests: ReliefTestCase {
    /// 3 arc-seconds where those were requested.
    func testTheLikeSourceFillsTheHoleFirst() throws {
        for source in ["VIEW1", "VIEW3", "COP3"] { try plant(source, ["N44E034"]) }
        XCTAssertEqual(folders(["copernicus3"]), ["COP3", "VIEW3", "VIEW1"])
        XCTAssertEqual(folders(["view1"]), ["VIEW1", "VIEW3"], "nobody is credited for Copernicus")
    }

    func testTheChosenGoInTheirOrder() throws {
        for source in ["VIEW1", "VIEW3", "COP3", "COP1"] { try plant(source, ["N44E034"]) }
        XCTAssertEqual(folders(["view3", "copernicus1", "view1"]), ["VIEW3", "COP1", "VIEW1", "COP3"])
        XCTAssertEqual(folders(["copernicus1"]), ["COP1", "VIEW1", "COP3", "VIEW3"], "1 arc-second first")
        XCTAssertEqual(folders(["copernicus3", "view1"]), ["COP3", "VIEW1", "VIEW3", "COP1"], "as the first")
    }

    func testARetiredSourceFillsNothing() throws {
        for source in ["COP1", "SRTM1", "ALOS1"] { try plant(source, ["N44E034"]) }
        XCTAssertEqual(folders(["copernicus1"]), ["COP1"])
    }

    /// The licence of FABDEM requires credit.
    func testACreditedSourceTheMapDoesNotNameFillsNothing() throws {
        for source in ["COP1", "FAB1"] { try plant(source, ["N44E034"]) }
        XCTAssertEqual(folders(["copernicus1"]), ["COP1"])
        XCTAssertEqual(folders(["fabdem1"]), ["FAB1", "COP1"])
    }

    func testASourceWhoseCreditTheMapCarriesMayFillIt() {
        // FABDEM's credit has that of Copernicus in it.
        XCTAssertEqual(DEMDirectories.uncredited(chosen: ["fabdem1"]), ["ged1"])
        XCTAssertEqual(DEMDirectories.uncredited(chosen: ["copernicus1"]), ["fab1", "ged1"])
        XCTAssertEqual(
            DEMDirectories.uncredited(chosen: ["view1", "view3"]),
            ["cop1", "cop3", "fab1", "ged1"]
        )
        XCTAssertEqual(DEMDirectories.uncredited(chosen: ["gedtm1", "fabdem1"]), [])
    }

    /// Its tiles may be cut short.
    func testAFolderBeingUnpackedIsNone() throws {
        try plant("VIEW3", ["N44E034"])
        let folder = Paths.hgtCache.appendingPathComponent("VIEW3", isDirectory: true)
        try plant("VIEW3/" + ViewfinderStaging.unpackFolder(in: folder).lastPathComponent + "/VIEW1", ["N44E034"])
        XCTAssertEqual(folders(["view3"]), ["VIEW3"])
    }

    private func folders(_ chosen: [String]) -> [String] {
        DEMDirectories.ranked(chosen: chosen).map(\.lastPathComponent)
    }
}
