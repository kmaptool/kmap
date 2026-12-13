import XCTest

@testable import kmap

final class ContoursCommandTests: XCTestCase {
    private func run(_ arguments: [String]) -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let written = CLICapture.of { code = ContoursCommand(arguments: arguments).run() }
        return (code, written.out, written.error)
    }

    func testAValueThatIsNoNumberIsRefused() {
        for flag in ["major", "medium", "start-node-id", "start-way-id"] {
            for value in ["q", "-1"] {
                let made = run(["absent.hgt", "--\(flag)=\(value)"])
                XCTAssertEqual(made.code, CLIExit.refused, flag)
                XCTAssertEqual(made.error, "--\(flag) must be a whole number, 0 or more\n")
            }
        }
        XCTAssertEqual(run(["absent.hgt", "--clip=1,x,2,3,4"]).code, CLIExit.refused)
        XCTAssertEqual(run(["absent.hgt", "--clip=43,2,42,1"]).code, CLIExit.refused)
        XCTAssertEqual(run(["absent.hgt", "--step=0"]).code, CLIExit.refused)
        XCTAssertEqual(run(["absent.hgt", "--flatness=-1"]).code, CLIExit.refused)
    }

    /// A slope of 4 m a row with every other column 2 m higher, so its contours zigzag. The heights
    /// are even: an odd level meets no node.
    private func tile(_ n: Int, named name: String = "N00E000", in folder: URL) throws -> URL {
        let file = folder.appendingPathComponent(name + ".hgt")
        var bytes = Data(capacity: n * n * 2)
        for row in 0..<n {
            for column in 0..<n {
                let height = 2 + row * 4 + column % 2 * 2
                bytes.append(contentsOf: [UInt8(height >> 8), UInt8(height & 0xFF)])
            }
        }
        try bytes.write(to: file)
        return file
    }

    private func census(_ out: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        for part in out.split(separator: "\n")[0].components(separatedBy: ", ") {
            let words = part.split(separator: " ")
            counts[String(words[0])] = Int(words[1])
        }
        return counts
    }

    func testEveryFlagOfTheTracerReachesIt() throws {
        let tile = try tile(1201, in: scratchFolder()).path
        func count(_ flags: String...) -> [String: Int] { census(run([tile, "--step=2503"] + flags).out) }
        let plain = count()
        XCTAssertEqual(plain["levels"], 1)
        XCTAssertEqual(plain["lines"], 1)
        let raw = count("--raw", "--no-split")
        XCTAssertEqual(raw["vertices"], 2401, "a crossing in every column and between every 2")
        XCTAssertEqual(raw["lines"], 1)
        XCTAssertEqual(count("--raw")["lines"], 2, "over 2000 points are cut")
        XCTAssertLessThan(count("--flatness=0.1")["vertices"] ?? .max, plain["vertices"] ?? 0)
        XCTAssertEqual(count("--clip=0.5,0,1,1")["lines"], 0, "the northern half is lower")
        XCTAssertEqual(census(run([tile, "--step=1201"]).out)["levels"], 3)
    }

    func testTheMeasurementsAreInTheData() throws {
        let tile = try tile(5, in: scratchFolder())
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        let written = CLICapture.of {
            CLIOutput.begin(CLIOptions(json: true), command: "contours")
            _ = ContoursCommand(
                arguments: [tile.path, "--step=2", "--lengths", "--per-level", "--collinear", "--deviation"]
            ).run()
        }.out
        for field in ["lengths", "perLevel", "collinearity", "deviationDegrees"] {
            XCTAssertTrue(written.contains("\"\(field)\":"), field)
        }
    }

    /// A result followed by an error would be a contradiction.
    func testARunThatCannotWriteHasNoResult() throws {
        let folder = try scratchFolder(), tile = try tile(5, in: folder)
        defer { CLIOutput.begin(CLIOptions(), command: "test") }
        for flag in ["--out", "--dump-paths"] {
            var code: Int32 = 0
            let written = CLICapture.of {
                CLIOutput.begin(CLIOptions(json: true), command: "contours")
                code = ContoursCommand(arguments: [tile.path, "--step=2", flag, folder.path + "/no/x"]).run()
            }.out
            XCTAssertEqual(code, CLIExit.failed, flag)
            XCTAssertTrue(written.contains("\"event\":\"error\""), written)
            XCTAssertFalse(written.contains("\"event\":\"result\""), written)
        }
    }

    func testABoxOver180ReachesTheTilesOfBothSides() throws {
        let folder = try scratchFolder()
        for name in ["N00E179", "N00W180"] {
            let tile = try tile(5, named: name, in: folder).path
            let whole = census(run([tile, "--step=2"]).out)
            XCTAssertGreaterThan(whole["lines"] ?? 0, 0)
            XCTAssertEqual(census(run([tile, "--step=2", "--clip=-1,176,2,183"]).out), whole, name)
            XCTAssertEqual(census(run([tile, "--step=2", "--clip=-1,10,2,20"]).out)["lines"], 0, name)
        }
    }
}
