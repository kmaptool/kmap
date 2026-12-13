import XCTest

@testable import kmap

final class CLITests: XCTestCase {
    private func run(_ arguments: [String]) async -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let written = await CLICapture.awaiting { code = await CLI.run(arguments) }
        return (code, written.out, written.error)
    }

    func testAnUnknownCommandIsRefusedWithTheUsage() async {
        let made = await run(["frobnicate"])
        XCTAssertEqual(made.code, CLIExit.refused)
        XCTAssertEqual(made.error, "unknown command: frobnicate\n")
        XCTAssertTrue(made.out.contains(UsageText.whole))
    }

    func testNoCommandAtAllIsTheUsage() async {
        let made = await run(["--verbose"])
        XCTAssertEqual(made.code, 0)
        XCTAssertEqual(made.out, UsageText.whole + "\n")
    }

    func testInstallHasAHelpOfItsOwn() async {
        let install = await run(["install", "--help"])
        XCTAssertEqual(install.out, InstallHelp.text + "\n")
        let build = await run(["build", "-h"])
        XCTAssertEqual(build.out, UsageText.whole + "\n")
    }

    func testTheVersionHas3Spellings() async {
        for name in ["-v", "--version", "version"] {
            let made = await run([name])
            XCTAssertEqual(made.out, Version.full + "\n", name)
        }
    }

    /// Dropped silently, it would be missing from the run.
    func testAFlagLeftWithoutItsValueIsRefused() async {
        for (line, flag) in [
            (["split", "a.pbf", "--output-dir", "d", "--use-areas"], "use-areas"),
            (["repair-roads", "a.pbf", "b.pbf", "--sources"], "sources"),
            (["dem-cost", "monaco", "--sources"], "sources"),
            (["typgen", "p.txt", "--out"], "out"), (["extract-typ", "a.img", "--out"], "out"),
            (["make-gpi", "a.pbf", "b.gpi", "--category"], "category"), (["coverage", "a.img", "--step"], "step")
        ] {
            let made = await run(line)
            XCTAssertEqual(made.code, CLIExit.refused, flag)
            XCTAssertEqual(made.error, "missing value for --\(flag): --\(flag)=<value>\n")
        }
    }

    func testAPlusWithoutRegionsAsksForOne() async {
        let made = await run(["dem-cost", "+"])
        XCTAssertEqual(made.code, CLIExit.refused)
        XCTAssertTrue(made.error.hasPrefix("usage: kmap dem-cost"), made.error)
    }

    func testEveryNameLeadsToItsOwnCommand() {
        let others = ["-h": "Help", "--help": "Help", "-v": "Version", "--version": "Version"]
        for (name, command) in CLI.commands {
            let expected = others[name] ?? name.replacingOccurrences(of: "-", with: "")
            XCTAssertEqual(
                String(describing: command).lowercased(),
                expected.lowercased() + "command",
                name
            )
        }
    }
}
