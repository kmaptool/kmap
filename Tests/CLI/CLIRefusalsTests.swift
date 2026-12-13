import XCTest

@testable import kmap

final class CLIRefusalsTests: XCTestCase {
    private func refusal(of line: [String]) async -> String {
        var code: Int32 = 0
        let written = await CLICapture.awaiting { code = await CLI.run(line) }
        XCTAssertEqual(code, CLIExit.refused, line.joined(separator: " "))
        return written.error
    }

    /// Written over its own input, an extract would be lost to a few kilobytes of POIs.
    func testAPassWritingOverItsInputIsRefused() async throws {
        let file = try scratchFolder().appendingPathComponent("same.osm.pbf")
        try FileTools.write("extract", to: file)
        for command in ["make-gpi", "repair-roads"] {
            for out in [file.path, file.path + "/"] {
                let code = await CLI.run([command, file.path, out])
                XCTAssertEqual(code, 2, "\(command) \(out)")
            }
        }
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "extract")
    }

    func testAProfileOptionWithoutAValueIsNotAMissingProfile() async {
        for option in ["--profile", "--profile="] {
            let said = await refusal(of: ["build", "region-a", option])
            XCTAssertEqual(said, "missing value for --profile: --profile=<value>\n")
        }
        let said = await refusal(of: ["build", "region-a", "--profile=none-such"])
        XCTAssertEqual(said, "profile not found: \"none-such\" — see `kmap profiles`\n")
    }

    func testAMissingInputIsNamed() async throws {
        let absent = try scratchFolder().path + "/none"
        for (line, why) in [
            (["tif", absent], "file"), (["contours", absent], "file"),
            (["split", "a.osm.pbf", "--output-dir", "o", "--use-areas", absent], "file"),
            (["tif2hgt", "N10E020", "--dir", absent, "--out", "a.hgt"], "folder")
        ] {
            var code: Int32 = 0
            let written = await CLICapture.awaiting { code = await CLI.run(line) }
            XCTAssertEqual(code, CLIExit.failed, line[0])
            XCTAssertEqual(written.error, "\(why) not found: \(absent)\n")
        }
    }

    func testAFlagToRegionsIsRefused() async {
        let code = await CLI.run(["regions", "--bogus"])
        XCTAssertEqual(code, 2)
    }

    func testHelpAfterACommandShowsTheUsage() async {
        for command in ["typdump", "regions", "recover", "make-gpi"] {
            let code = await CLI.run([command, "--help"])
            XCTAssertEqual(code, 0, command)
        }
    }

    func testABuildRefusesAnOverlapOffItsStep() async {
        let said = await refusal(of: ["build", "region-a", "--overlap=100"])
        XCTAssertEqual(said, "--overlap=100 is not a multiple of 128\n")
    }

    func testAttachingToAMissingMapFailsBeforeAnyQuestion() async {
        var code: Int32 = 0
        let written = await CLICapture.awaiting {
            code = await CLI.run(["recover", "/nonexistent-\(UUID().uuidString).img", "--attach"])
        }
        XCTAssertEqual(code, CLIExit.failed)
        XCTAssertTrue(written.error.hasPrefix("recover: "), written.error)
        XCTAssertEqual(written.out, "", "the question is not printed")
    }

    func testRecoverDoesNotTakeMoreWithNamedExtracts() async {
        let code = await CLI.run(["recover", "a.img", "--more", "--extract=b.osm.pbf"])
        XCTAssertEqual(code, 2)
    }

    /// A second map would be ignored.
    func testRecoverTakesOneMap() async {
        let code = await CLI.run(["recover", "a.img", "b.img"])
        XCTAssertEqual(code, 2)
    }

    /// The run gets as far as the files, which are not there.
    func testSplitTakesSeveralExtracts() async {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-split-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let code = await CLI.run(["split", "no-a.osm.pbf", "no-b.osm.pbf", "--output-dir", out.path])
        XCTAssertEqual(code, CLIExit.failed)
        let none = await CLI.run(["split", "--output-dir", out.path])
        XCTAssertEqual(none, CLIExit.refused)
    }

    func testATypoOrAStrayArgumentIsRefused() async {
        for line in [
            ["fetch-dem", "N00E000", "--sorce=view1"],
            ["dem-cost", "monaco", "--source=copernicus1"],
            ["dem-cost", "monaco", "--sources=bogus"],
            ["repair-roads", "in.pbf", "out.pbf", "--no-bridge"],
            ["repair-roads", "in.pbf", "out.pbf", "extra.pbf"],
            ["split", "in.pbf", "--output-dir", "tiles", "--max-node", "800000"],
            ["contours", "t.hgt", "--setp", "10"],
            ["burn-peaks", "--pbf", "a.pbf", "b.pbf", "--hgt-dir", "d", "--out", "o.pbf"],
            ["typinfo", "map.img", "--bogus"],
            ["styles", "--bogus"],
            ["doctor", "--bogus"],
            ["hideable", "--regenrate"]
        ] {
            let code = await CLI.run(line)
            XCTAssertEqual(code, 2, line.joined(separator: " "))
        }
    }

    func testAnImpossibleNumberIsRefused() async {
        for bad in [
            "--heap=0", "--heap=99999", "--connections=0", "--connections=17",
            "--repair-radius=-1", "--repair-radius=500", "--memory=0",
            "--heap=lots", "--connections=some",
            // mkgmap would stop on these only at the compile, after the download.
            "--code-page=125", "--code-page=12345", "--code-page=-1"
        ] {
            let said = await refusal(of: ["build", "region-a", bad])
            XCTAssertTrue(said.contains(String(bad.prefix { $0 != "=" })), said)
        }
    }

    func testAFlagBuildDoesNotKnowIsRefusedNotIgnored() async {
        for bad in ["--no-contorus", "--sources=copernikus1", "--sources=", "--dem=yes", "--dem=no", "--no-sea=1"] {
            let said = await refusal(of: ["build", "region-a", bad])
            XCTAssertTrue(said.contains(String(bad.prefix { $0 != "=" })), said)
        }
        XCTAssertEqual(DEMSources.unknownIDs(in: "copernicus1, view3,fabdem1,gedtm1,copernicus90"), [])
        XCTAssertEqual(DEMSources.unknownIDs(in: "copernicus1,mars"), ["mars"])
        // By their exact names: a word that only starts like one is not one.
        XCTAssertEqual(DEMSources.unknownIDs(in: "view1,view2,srtm1,alos1"), ["view2", "srtm1", "alos1"])
    }
}
