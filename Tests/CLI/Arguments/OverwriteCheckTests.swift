import XCTest

@testable import kmap

final class OverwriteCheckTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")

    override func setUpWithError() throws { folder = try scratchFolder() }

    func testAnOutputIsTheInputByAnyPath() throws {
        let file = folder.appendingPathComponent("map.img"), link = folder.appendingPathComponent("link.img")
        try FileTools.write("map", to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        let around = folder.appendingPathComponent("x/../map.img")
        let slash = URL(fileURLWithPath: file.path + "/", isDirectory: true)
        for (out, input) in [(file, file), (link, file), (around, file), (slash, file), (file, slash)] {
            XCTAssertEqual(
                OverwriteCheck.refusal("recover", writing: [nil, out], reading: [input]),
                "recover: the output file is the input file — name another file",
                "\(out) \(input)"
            )
        }
        #if !os(Windows)
        let hard = folder.appendingPathComponent("hard.img")
        XCTAssertTrue(FileTools.hardLink(file, at: hard))
        XCTAssertNotNil(OverwriteCheck.refusal("recover", writing: [hard], reading: [file]))
        #endif
        let other = folder.appendingPathComponent("other.img")
        XCTAssertNil(OverwriteCheck.refusal("recover", writing: [nil, other], reading: [file]))
        XCTAssertEqual(
            OverwriteCheck.refusal("recover", writing: [other, nil, other], reading: [file]),
            "recover: 2 outputs are the same file"
        )
    }

    func testNoCommandWritesOverWhatItReads() async throws {
        let file = folder.appendingPathComponent("N10E020.tif"), bytes = "what was there"
        let path = file.path, dir = folder.path
        for (name, line) in [
            ("palette", ["typgen", path, "--out", path]), ("contours", ["contours", path, "--out", path]),
            ("contour paths", ["contours", path, "--dump-paths", path]), ("tif", ["tif", path, "--dump", path]),
            ("tif2hgt", ["tif2hgt", "N10E020", "--dir", dir, "--out", path]),
            ("elements", ["img-elements", path, "--out", path]),
            ("scan", ["osm-scan", path, "--load", "--dump", path]), ("gpi", ["make-gpi", path, path]),
            ("roads", ["repair-roads", path, path]), ("recover", ["recover", path, "--out", path]),
            ("recover sheet", ["recover", path, "--sheet", path]),
            ("hideable", ["hideable", "--points", path, "--out", path]),
            ("recover extract", ["recover", "a.img", "--extract", path, "--out", path])
        ] {
            try FileTools.write(bytes, to: file)
            var code: Int32 = 0
            let written = await CLICapture.awaiting { code = await CLI.run(line) }
            XCTAssertEqual(code, CLIExit.refused, name)
            XCTAssertTrue(
                written.error.hasSuffix(": the output file is the input file — name another file\n"),
                written.error
            )
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), bytes, name)
        }
    }

    /// Both are part of the input, beside the palette.
    func testAPaletteKeepsItsIconsAndPatterns() throws {
        let palette = folder.appendingPathComponent("palette.txt").path
        for name in ["points.txt", "graphics.txt"] {
            var code: Int32 = 0
            _ = CLICapture.of { code = TypgenCommand(arguments: [palette, "--out", folder.path + "/" + name]).run() }
            XCTAssertEqual(code, CLIExit.refused, name)
        }
    }

    func testTheAssetsAreNotWrittenOver() throws {
        let asset = try XCTUnwrap(AssetEmbedder.assets.first).path
        var code: Int32 = 0
        _ = CLICapture.of {
            code = EmbedAssetsCommand(arguments: ["--assets", folder.path, "--out", folder.path + "/" + asset]).run()
        }
        XCTAssertEqual(code, CLIExit.refused)
    }

    /// Neither file exists yet.
    func test2NewOutputsAreComparedByTheirPlace() throws {
        let real = folder.appendingPathComponent("real"), link = folder.appendingPathComponent("link")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        func refusal(_ a: URL, _ b: URL) -> String? { OverwriteCheck.refusal("x", writing: [a, b], reading: []) }
        XCTAssertNotNil(refusal(real.appendingPathComponent("a.txt"), link.appendingPathComponent("a.txt")))
        XCTAssertNotNil(refusal(real.appendingPathComponent("a"), URL(fileURLWithPath: real.path + "/a/")))
        try FileTools.write("", to: folder.appendingPathComponent("case"))
        for (one, other) in [("a.txt", "A.txt"), ("stra\u{DF}e", "STRASSE")] {
            XCTAssertEqual(
                refusal(real.appendingPathComponent(one), link.appendingPathComponent(other)) != nil,
                FileTools.exists(folder.appendingPathComponent("CASE")),
                one
            )
        }
        XCTAssertNil(refusal(real.appendingPathComponent("a.txt"), folder.appendingPathComponent("a.txt")))
    }

    func testAFolderIsNoOutput() async throws {
        let file = folder.appendingPathComponent("a.osm.pbf"), inside = folder.appendingPathComponent("d")
        try FileTools.write("", to: file)
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        for line in [["repair-roads", file.path, inside.path], ["contours", file.path, "--out", inside.path]] {
            var code: Int32 = 0
            let written = await CLICapture.awaiting { code = await CLI.run(line) }
            XCTAssertEqual(code, CLIExit.refused, line[0])
            let why = t("%@ is a folder — name a file in it", Paths.display(inside))
            XCTAssertEqual(written.error, "\(line[0]): \(why)\n")
        }
        XCTAssertTrue(FileTools.isDirectory(inside))
    }
}
