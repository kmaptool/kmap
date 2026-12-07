import XCTest

@testable import kmap

final class GmapBundleTests: MapOptionsTestCase {
    func testTheRunNamesTheOverviewAndAsksForProfiles() {
        let build = context()
        XCTAssertEqual(
            gmap(build).options(tiles: []),
            ["--overview-mapname=63070000", "--overview-mapnumber=63070000", "--show-profiles=1"],
            "no DEM layer, so no relief for the overview"
        )
    }

    func testTheFolderIsFoundBesideTheIndexFiles() throws {
        _ = try folder("out/kmap 2026.09 6307.gmap")
        try FileTools.write(Data("x".utf8), to: scratch.appendingPathComponent("out/63070000.mdx"))
        XCTAssertEqual(
            GmapBundle.folder(in: scratch.appendingPathComponent("out"))?.lastPathComponent,
            "kmap 2026.09 6307.gmap"
        )
    }

    func testAFolderNamedFromADotIsFoundToo() throws {
        _ = try folder("out/.5 Lorem 2026.09 6307.gmap")
        XCTAssertEqual(
            GmapBundle.folder(in: scratch.appendingPathComponent("out"))?.lastPathComponent,
            ".5 Lorem 2026.09 6307.gmap"
        )
    }

    func testTheFolderIsFoundInsideAWrapperToo() throws {
        // As another mkgmap release does.
        _ = try folder("out/here.gmapi/here.gmap")
        XCTAssertEqual(
            GmapBundle.folder(in: scratch.appendingPathComponent("out"))?.lastPathComponent,
            "here.gmap"
        )
    }

    func testAFileWithTheExtensionIsNotTheFolder() throws {
        let out = try folder("out")
        try FileTools.write(Data("x".utf8), to: out.appendingPathComponent("stray.gmap"))
        XCTAssertNil(GmapBundle.folder(in: out))
        XCTAssertNil(GmapBundle.folder(in: scratch.appendingPathComponent("absent")))
    }

    func testTheOverviewOfTheBaseCampFolderHasReliefToo() {
        let options = gmap(context(), demCells: [scratch.appendingPathComponent("dem-cells")]).options(tiles: [])
        XCTAssertTrue(options.contains("--overview-dem-dist=\(DEMOptions.overviewDistance)"))
        XCTAssertTrue(options.contains { $0.hasPrefix("--dem=") })
    }

    private func folder(_ path: String) throws -> URL {
        let url = scratch.appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
