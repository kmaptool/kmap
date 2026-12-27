import XCTest

@testable import kmap

final class DataPackCheckTests: XCTestCase {
    func testOnlyAnInstalledPackIsAskedAbout() async throws {
        let folder = try scratchFolder()
        func pack(_ id: ToolID, _ name: String) throws -> DataPack {
            let url = try XCTUnwrap(URL(string: "https://kmap.invalid/\(name)"))
            return DataPack(
                id: id,
                url: url,
                file: folder.appendingPathComponent(name),
                what: name,
                withoutIt: ""
            )
        }
        let (here, gone) = (try pack(.sea, "here"), try pack(.bounds, "gone"))
        try ZipFixture.whole(bytes: 2_000_000).write(to: here.file)
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .everyBuild }
        let before = build.settings.settings.dataChecked
        defer { build.settings.update { $0.dataChecked = before } }
        let updates = await DataPackCheck(context: build, packs: [here, gone]).run()
        XCTAssertEqual(updates.count, 0)
        let said = build.log.snapshot().map(\.text)
        XCTAssertEqual(said.count, 1)
        XCTAssertTrue(said[0].hasPrefix("here: update check failed, the copy on disk is used — "), said[0])
        XCTAssertNotNil(build.settings.settings.dataChecked["sea"], "not asked again too soon")
        XCTAssertNil(build.settings.settings.dataChecked["bounds"])
    }

    /// Its fetch may fail or be stopped, and the next build requests it again.
    func testAPackWithNewsIsNotSettledByTheCheck() async throws {
        let file = try scratchFolder().appendingPathComponent("pack")
        try ZipFixture.whole(bytes: 2_000_000).write(to: file)
        let pack = DataPack(id: .sea, url: file, file: file, what: "pack", withoutIt: "")
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .everyBuild }
        let before = build.settings.settings.dataChecked
        defer { build.settings.update { $0.dataChecked = before } }
        build.settings.update { $0.dataChecked = [:] }
        let check = DataPackCheck(context: build, packs: [pack]) { _ in
            DataPackNews(size: 10, lastModified: nil, published: nil)
        }
        let updates = await check.run()
        XCTAssertEqual(updates.count, 1)
        XCTAssertNil(build.settings.settings.dataChecked["sea"])
    }

    func testWithUpdatesOffNoMirrorIsAsked() async throws {
        let file = try scratchFolder().appendingPathComponent("pack")
        try ZipFixture.whole(bytes: 2_000_000).write(to: file)
        let url = try XCTUnwrap(URL(string: "https://kmap.invalid/pack"))
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .never }
        let updates = await DataPackCheck(
            context: build,
            packs: [DataPack(id: .sea, url: url, file: file, what: "pack", withoutIt: "")]
        )
        .run()
        XCTAssertEqual(updates.count, 0)
        XCTAssertNil(build.settings.settings.dataChecked["sea"])
    }

    func testAStoppedCheckIsNoCheck() async throws {
        let file = try scratchFolder().appendingPathComponent("pack")
        try ZipFixture.whole(bytes: 2_000_000).write(to: file)
        let pack = DataPack(id: .sea, url: file, file: file, what: "pack", withoutIt: "")
        let build = PipelineFixture.context()
        build.settings.overrideForRun { $0.toolchainUpdates = .everyBuild }
        let before = build.settings.settings.dataChecked
        defer { build.settings.update { $0.dataChecked = before } }
        build.settings.update { $0.dataChecked = [:] }
        let check = DataPackCheck(context: build, packs: [pack]) { _ in
            build.control.cancel()
            throw CancellationError()
        }
        _ = await check.run()
        XCTAssertEqual(build.log.snapshot().map(\.text), [])
        XCTAssertNil(build.settings.settings.dataChecked["sea"])
    }
}
