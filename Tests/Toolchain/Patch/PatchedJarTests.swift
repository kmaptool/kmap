import XCTest

@testable import kmap

final class PatchedJarTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-tools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testTheMarkerIsWhatSaysAJarCarriesThePatch() throws {
        try XCTSkipUnless(
            Archive.isAvailable && ProgramSearch.which("zip") != nil,
            "this reads a jar with the machine's zip and unzip"
        )
        let plain = directory.appendingPathComponent(MkgmapPatch.jarName)
        try makeZip(at: plain, holding: ["something.properties": "nothing to see"])
        XCTAssertFalse(PatchedJar.state(of: plain).isCurrent, "named like the patched jar, and is not")

        let patched = directory.appendingPathComponent("renamed-by-someone.jar")
        try makeZip(at: patched, holding: [PatchMarker.name: "patch-version: \(MkgmapPatch.version)\n"])
        XCTAssertTrue(PatchedJar.state(of: patched).isCurrent, "carries the marker under another name")
    }

    func testTheMarkerSaysWhichJavaThePatchIsCompiledFor() throws {
        try XCTSkipUnless(
            Archive.isAvailable && ProgramSearch.which("zip") != nil,
            "this reads a jar with the machine's zip and unzip"
        )
        let jar = directory.appendingPathComponent("released.jar")
        try makeZip(at: jar, holding: [PatchMarker.name: "patch-version: 22\r\nclass-release: 21\r\n"])
        let state = PatchedJar.state(of: jar)
        XCTAssertEqual(state.version, 22)
        XCTAssertEqual(state.release, 21)
        let older = directory.appendingPathComponent("older-marker.jar")
        try makeZip(at: older, holding: [PatchMarker.name: "patch-version: 22\n"])
        XCTAssertNil(PatchedJar.state(of: older).release, "a marker from before it said")
    }

    func testAnOlderPatchReadsAsOutdatedNotAsPatched() throws {
        try XCTSkipUnless(
            Archive.isAvailable && ProgramSearch.which("zip") != nil,
            "this reads a jar with the machine's zip and unzip"
        )
        let old = directory.appendingPathComponent("old-patch.jar")
        try makeZip(at: old, holding: [PatchMarker.name: "option: --x-shape-clip-overlap\n"])
        XCTAssertEqual(PatchedJar.state(of: old).version, 1)
        XCTAssertFalse(PatchedJar.state(of: old).isCurrent, "an old patch must ask to be rebuilt")

        let current = directory.appendingPathComponent("current-patch.jar")
        try makeZip(at: current, holding: [PatchMarker.name: "patch-version: \(MkgmapPatch.version)\n"])
        XCTAssertEqual(PatchedJar.state(of: current).version, MkgmapPatch.version)
        XCTAssertTrue(PatchedJar.state(of: current).isCurrent)

        let future = directory.appendingPathComponent("future-patch.jar")
        try makeZip(at: future, holding: [PatchMarker.name: "patch-version: \(MkgmapPatch.version + 5)\n"])
        XCTAssertTrue(PatchedJar.state(of: future).isCurrent, "a newer patch is not worse than ours")
    }

    func testSomethingThatIsNotAJarAtAllIsNotPatched() throws {
        XCTAssertFalse(PatchedJar.state(of: directory.appendingPathComponent("absent.jar")).isCurrent)
        let rubbish = directory.appendingPathComponent("rubbish.jar")
        try FileTools.write(Data("not a zip".utf8), to: rubbish)
        XCTAssertFalse(PatchedJar.state(of: rubbish).isCurrent)
    }

    private func makeZip(at url: URL, holding files: [String: String]) throws {
        let zipBinary = try XCTUnwrap(ProgramSearch.which("zip"), "no zip on this machine")
        let staging = directory.appendingPathComponent("staging-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        for (name, body) in files {
            try body.write(
                to: staging.appendingPathComponent(name),
                atomically: true,
                encoding: .utf8
            )
        }
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: zipBinary)
        zip.arguments = ["-q", "-r", url.path, "."]
        zip.currentDirectoryURL = staging
        zip.standardOutput = FileHandle.nullDevice
        zip.standardError = FileHandle.nullDevice
        try zip.run()
        waitForExit(zip)
        try FileManager.default.removeItem(at: staging)
    }

    func testAJarBuiltAgainIsReadAgain() throws {
        try XCTSkipUnless(Archive.isAvailable && ProgramSearch.which("zip") != nil, "no zip on this machine")
        let jar = directory.appendingPathComponent("again.jar")
        try makeZip(at: jar, holding: [PatchMarker.name: "patch-version: 1\n"])
        XCTAssertEqual(PatchedJar.state(of: jar).version, 1)
        try FileManager.default.removeItem(at: jar)
        try makeZip(at: jar, holding: [PatchMarker.name: "patch-version: 20\nclass-release: 21\n"])
        XCTAssertEqual(PatchedJar.state(of: jar), PatchState(version: 20, release: 21))
    }
}
