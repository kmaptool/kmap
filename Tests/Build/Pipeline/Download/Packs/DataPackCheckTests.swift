import XCTest

@testable import kmap

final class DataPackCheckTests: XCTestCase {
    func testOnlyAnInstalledPackIsAskedAbout() async throws {
        let folder = try scratchFolder()
        func pack(_ name: String) throws -> DataPack {
            let url = try XCTUnwrap(URL(string: "https://kmap.invalid/\(name)"))
            return DataPack(id: name, url: url, file: folder.appendingPathComponent(name), what: name)
        }
        let (here, gone) = (try pack("here"), try pack("gone"))
        try Data(count: 2_000_000).write(to: here.file)
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .everyBuild }
        let before = build.settings.settings.dataChecked
        defer { build.settings.update { $0.dataChecked = before } }
        let updates = await DataPackCheck(context: build, packs: [here, gone]).run()
        XCTAssertEqual(updates.count, 0)
        XCTAssertEqual(build.log.snapshot().map(\.text), ["here is current"])
        XCTAssertNotNil(build.settings.settings.dataChecked["here"], "not asked again too soon")
        XCTAssertNil(build.settings.settings.dataChecked["gone"])
    }

    func testWithUpdatesOffNoMirrorIsAsked() async throws {
        let file = try scratchFolder().appendingPathComponent("pack")
        try Data(count: 2_000_000).write(to: file)
        let url = try XCTUnwrap(URL(string: "https://kmap.invalid/pack"))
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .never }
        let updates = await DataPackCheck(
            context: build,
            packs: [DataPack(id: "pack", url: url, file: file, what: "pack")]
        )
        .run()
        XCTAssertEqual(updates.count, 0)
        XCTAssertNil(build.settings.settings.dataChecked["pack"])
    }
}
