import XCTest

@testable import kmap

final class CLIFlagsTests: XCTestCase {
    func testBothSpellingsOfAValueRead() {
        let equals = CLIFlags(["--out=sheet.txt"], valued: ["out"])
        let spaced = CLIFlags(["--out", "sheet.txt"], valued: ["out"])
        XCTAssertEqual(equals.value("out"), "sheet.txt")
        XCTAssertEqual(spaced.value("out"), "sheet.txt")
        XCTAssertTrue(spaced.has("out"))
        XCTAssertTrue(spaced.positionals.isEmpty, "the value is not a positional")
    }

    func testOnlyADeclaredFlagTakesTheNextArgument() {
        let flags = CLIFlags(["--quiet", "map.img", "--step", "0.5"], valued: ["step"])
        XCTAssertTrue(flags.has("quiet"))
        XCTAssertNil(flags.value("quiet"))
        XCTAssertEqual(flags.positionals, ["map.img"])
        XCTAssertEqual(flags.double("step"), 0.5)
    }

    func testAValuedFlagDoesNotSwallowTheFlagAfterIt() {
        // `--attach` is no file name.
        let flags = CLIFlags(["map.img", "--out", "--attach"], valued: ["out"])
        XCTAssertTrue(flags.has("out"))
        XCTAssertNil(flags.value("out"))
        XCTAssertTrue(flags.has("attach"))
    }

    func testAFlagThatShouldHoldANumberButDoesNotIsNamed() {
        let flags = CLIFlags(["--step=nan", "--mapid=12,000", "--limit=4.5", "--radius=1e400", "--raw"], valued: [])
        XCTAssertEqual(flags.notNumbers(["step", "mapid", "limit", "radius", "absent"]), ["step", "mapid", "radius"])
        XCTAssertNil(flags.double("radius"))
        XCTAssertEqual(flags.notWholeNumbers(["limit"]), ["limit"])
        let bare = CLIFlags(["--step", "--raw"], valued: ["step"])
        XCTAssertEqual(bare.notNumbers(["step"]), ["step"])
    }

    func testARepeatedFlagKeepsEveryValue() {
        let flags = CLIFlags(
            ["map.img", "--extract", "a.pbf", "--extract=b.pbf"],
            valued: ["extract"]
        )
        XCTAssertEqual(flags.values("extract"), ["a.pbf", "b.pbf"])
        XCTAssertEqual(flags.value("extract"), "b.pbf", "the last one where one is asked for")
        XCTAssertEqual(flags.positionals, ["map.img"])
    }

    func testAValuedFlagAtTheEndIsMerelyPresent() {
        let flags = CLIFlags(["in.pbf", "--labels"], valued: ["labels"])
        XCTAssertTrue(flags.has("labels"))
        XCTAssertNil(flags.value("labels"))
        XCTAssertEqual(flags.positionals, ["in.pbf"])
    }

    func testASingleDashIsNotAFlag() {
        let flags = CLIFlags(["-h", "--", "x"])
        XCTAssertEqual(flags.positionals, ["-h", "--", "x"])
    }

    func testTheFlagsACommandReadsAreKnownToIt() {
        let flags = CLIFlags(
            ["t.hgt", "--step", "10", "--raw", "--no-split"],
            valued: ["step"],
            switches: ["raw", "no-split"]
        )
        XCTAssertNil(flags.refusal("contours", positionals: 1))
    }

    private func refused(_ arguments: [String]) -> String? {
        var code: Int32?
        let written = CLICapture.of {
            code = CLIFlags(arguments, valued: ["labels"], switches: ["force"]).refusal("repair-roads", positionals: 1)
        }
        XCTAssertEqual(code, written.error.isEmpty ? nil : CLIExit.refused)
        return code == nil ? nil : written.error
    }

    func testAValuedFlagWithoutItsValueIsRefused() {
        XCTAssertNil(refused(["a", "--labels=ru"]))
        for line in [["--labels"], ["--labels="], ["--labels=ru", "--labels="], ["--labels=ru", "--labels"]] {
            XCTAssertEqual(refused(line), "missing value for --labels: --labels=<value>\n", "\(line)")
        }
    }

    /// `--force=no` would turn it on.
    func testASwitchWithAValueIsRefused() {
        XCTAssertNil(refused(["a", "--force"]))
        XCTAssertEqual(refused(["a", "--force=no"]), "unexpected value for --force\n")
    }

    func testAnUndeclaredFlagAndAWordTooManyAreRefused() {
        XCTAssertEqual(refused(["--zz"]), "unknown option for kmap repair-roads: --zz\n")
        XCTAssertEqual(refused(["a", "b"]), "unexpected argument for kmap repair-roads: b\n")
    }
}
