import XCTest

@testable import kmap

final class CompileOutputTests: XCTestCase {
    func testAMissingCellIsCountedOnceAndNotLogged() {
        let line = "WARNING: HGTReader: file N45E006 not found"
        let (found, logged) = findings(line, line, "HGTReader: something not found")
        XCTAssertEqual(found.missingElevation, ["N45E006"])
        XCTAssertEqual(logged, [false, false, false])
    }

    func testAnOverflowNamesItsTile() {
        let (found, logged) = findings("SEVERE (63330007.osm.pbf): RGN section is too big", "RGN section too big")
        XCTAssertTrue(found.overflowed)
        XCTAssertEqual(found.denseTiles, [63_330_007])
        XCTAssertEqual(logged, [true, true])
        XCTAssertFalse(findings("RGN section is fine", "the map is too big").0.overflowed)
    }

    func testTheEndAndALackOfMemoryAreNoticed() {
        let (found, _) = findings("Number of ExitExceptions: 0 ", "java.lang.OutOfMemoryError: Java heap space")
        XCTAssertTrue(found.finishedCleanly)
        XCTAssertTrue(found.outOfMemory)
        XCTAssertFalse(findings("Number of ExitExceptions: 1").0.finishedCleanly)
    }

    func testARemarkOfTheRecordingJVMIsNotLogged() {
        XCTAssertEqual(findings("AOTConfiguration recorded: /x", "a line of mkgmap").logged, [false, true])
    }

    func testOnlyMkgmapsLastLineWithNoFailureCountsAsAFinish() {
        XCTAssertTrue(CompileOutput.isCleanFinish("Number of ExitExceptions: 0"))
        XCTAssertTrue(CompileOutput.isCleanFinish("Number of ExitExceptions: 0\r"))
        XCTAssertFalse(CompileOutput.isCleanFinish("Number of ExitExceptions: 1"))
        XCTAssertFalse(CompileOutput.isCleanFinish("Number of ExitExceptions: 10"))
        XCTAssertFalse(CompileOutput.isCleanFinish("Number of MapFailedExceptions: 0"))
    }

    private func findings(_ lines: String...) -> (CompileFindings, logged: [Bool]) {
        let output = CompileOutput(), logged = lines.map(output.take)
        return (output.findings, logged)
    }
}
