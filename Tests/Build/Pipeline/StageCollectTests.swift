import XCTest

@testable import kmap

/// Where a finished build's files go: a folder of its own, under names the map keeps.
final class StageCollectTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-collect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func build() -> BuildPipeline {
        let out = root.appendingPathComponent("out", isDirectory: true)
        return PipelineFixture.pipeline(workRoot: root.appendingPathComponent("work", isDirectory: true)) {
            $0.outputDirectory = out
        }
    }

    /// What the compile stage leaves: 1 card file per group.
    private func compiled(_ build: BuildPipeline, groups: [String], holding text: String) throws {
        for group in groups {
            let folder = build.workDirectory.appendingPathComponent("build/\(group)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: folder.appendingPathComponent("gmapsupp.img"))
        }
        build.outputGroups = groups
    }

    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    /// The same map built again lands beside the earlier build, under the same file
    /// names: nothing of the earlier one is replaced, and on a card the newer file is.
    func testABuildAgainTakesAFolderOfItsOwnAndTheSameFileNames() async throws {
        let build = build()
        let first = build.recipe.destinationDirectory
        try compiled(build, groups: ["a"], holding: "first")
        try await build.collect()
        try compiled(build, groups: ["a"], holding: "second")
        try await build.collect()

        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        let file = build.recipe.fileName()
        XCTAssertEqual(names(in: first), ["build-info.txt", file])
        XCTAssertEqual(names(in: second), ["build-info.txt", file])
        XCTAssertEqual(try Data(contentsOf: first.appendingPathComponent(file)), Data("first".utf8))
        XCTAssertEqual(try Data(contentsOf: second.appendingPathComponent(file)), Data("second".utf8))
        XCTAssertEqual(build.snapshot().outputs.map(\.url), [second.appendingPathComponent(file)])
    }

    /// A build with fewer parts than the one before leaves no part of that one beside its own.
    func testEveryPartLandsInTheSameFolder() async throws {
        let build = build()
        try compiled(build, groups: ["a", "b", "c"], holding: "3 parts")
        try await build.collect()
        try compiled(build, groups: ["a", "b"], holding: "2 parts")
        try await build.collect()
        let first = build.recipe.destinationDirectory
        XCTAssertEqual(names(in: first).filter { $0.hasSuffix(".img") }.count, 3)
        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        XCTAssertEqual(
            names(in: second).filter { $0.hasSuffix(".img") },
            [build.recipe.fileName(ordinal: 1, of: 2), build.recipe.fileName(ordinal: 2, of: 2)]
        )
    }

    /// An empty folder is free: a build that failed leaves no gap in the numbers. A
    /// folder holding anything, a hidden file too, or a file of that name, is another's.
    func testOnlyAFolderThatHoldsSomethingIsTaken() throws {
        let recipe = build().recipe
        let first = recipe.destinationDirectory
        let second = first.lastPathComponent + "-2"
        XCTAssertEqual(recipe.freeDestinationOnDisk, first, "nothing there yet")
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        XCTAssertEqual(recipe.freeDestinationOnDisk, first, "empty")
        try Data().write(to: first.appendingPathComponent(".hidden"))
        XCTAssertEqual(recipe.freeDestinationOnDisk.lastPathComponent, second, "a hidden file is a file")
        try FileManager.default.removeItem(at: first)
        try Data().write(to: first)
        XCTAssertEqual(recipe.freeDestinationOnDisk.lastPathComponent, second, "a file of that name")
    }

    /// The BaseCamp folder lands beside the card file, under the same name.
    func testTheBaseCampFolderLandsWithTheCardFile() async throws {
        let build = build()
        try compiled(build, groups: ["a"], holding: "img")
        let bundle = build.workDirectory.appendingPathComponent("build/made.gmap", isDirectory: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        try Data("xml".utf8).write(to: bundle.appendingPathComponent("Info.xml"))
        build.gmapBundle = bundle
        try await build.collect()
        XCTAssertEqual(
            names(in: build.recipe.destinationDirectory),
            ["build-info.txt", build.recipe.gmapName, build.recipe.fileName()].sorted()
        )
    }

    /// A numbered folder may be the own folder of a build running now: its lock is held,
    /// so the files go to the next one.
    func testAFolderAnotherBuildHoldsIsLeftToIt() async throws {
        let build = build()
        let first = build.recipe.destinationDirectory
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try Data().write(to: first.appendingPathComponent("earlier.img"))
        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        Paths.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: BuildPipeline.lock(BuildPipeline.outputLockPrefix, for: second)))
        try compiled(build, groups: ["a"], holding: "img")
        try await build.collect()
        withExtendedLifetime(held) {}
        XCTAssertEqual(names(in: second), [], "left to the build that holds it")
        XCTAssertEqual(names(in: URL(fileURLWithPath: first.path + "-3")), ["build-info.txt", build.recipe.fileName()])
    }

    /// Files that cannot be put in leave no folder behind, and nothing of the user's goes.
    func testAFailedPlacingLeavesNoEmptyFolder() async throws {
        let build = build()
        try compiled(build, groups: ["a"], holding: "img")
        // A source that is gone by the time it is placed.
        try FileManager.default.removeItem(
            at: build.workDirectory.appendingPathComponent("build/a/gmapsupp.img")
        )
        build.gmapBundle = build.workDirectory.appendingPathComponent("build/never-made.gmap")
        do {
            try await build.collect()
            XCTFail("the bundle was never made")
        } catch {
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.recipe.destinationDirectory.path))
    }

    /// A build with nothing to put in leaves no folder behind for the next one to step over.
    func testABuildWithNoOutputLeavesNoFolder() async throws {
        let build = build()
        try compiled(build, groups: [], holding: "")
        do {
            try await build.collect()
            XCTFail("nothing was compiled")
        } catch BuildError.noOutput {
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.recipe.destinationDirectory.path))
        XCTAssertEqual(build.recipe.freeDestinationOnDisk, build.recipe.destinationDirectory)
    }
}
