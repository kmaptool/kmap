import XCTest

@testable import kmap

final class CollectStageTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-collect-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// On a card the newer file replaces the earlier.
    func testABuildAgainTakesAFolderOfItsOwnAndTheSameFileNames() throws {
        let build = self.build()
        let first = build.recipe.destinationDirectory
        try collect(compiled(build, groups: ["a"], holding: "first"), build)
        let outputs = try collect(compiled(build, groups: ["a"], holding: "second"), build)

        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        let file = build.recipe.fileName()
        XCTAssertEqual(names(in: first), ["build-info.txt", file])
        XCTAssertEqual(names(in: second), ["build-info.txt", file])
        XCTAssertEqual(try Data(contentsOf: first.appendingPathComponent(file)), Data("first".utf8))
        XCTAssertEqual(try Data(contentsOf: second.appendingPathComponent(file)), Data("second".utf8))
        XCTAssertEqual(outputs.map(\.url), [second.appendingPathComponent(file)])
    }

    func testEveryPartLandsInTheSameFolder() throws {
        let build = self.build()
        try collect(compiled(build, groups: ["a", "b", "c"], holding: "3 parts"), build)
        try collect(compiled(build, groups: ["a", "b"], holding: "2 parts"), build)
        let first = build.recipe.destinationDirectory
        XCTAssertEqual(names(in: first).filter { $0.hasSuffix(".img") }.count, 3)
        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        XCTAssertEqual(
            names(in: second).filter { $0.hasSuffix(".img") },
            [build.recipe.fileName(ordinal: 1, of: 2), build.recipe.fileName(ordinal: 2, of: 2)]
        )
    }

    /// A hidden file counts too, and a file of that name.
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

    /// Of another computer, or of a kmap with its own locks.
    func testTheFolderThatAnotherKmapCopiesIntoIsTaken() throws {
        let build = self.build(), folder = build.recipe.destinationDirectory
        Paths.ensure(folder)
        let copy = FileTools.copy(of: folder.appendingPathComponent("map.img"))
        try Data().write(to: copy)
        try collect(compiled(build, groups: ["a"], holding: "img"), build)
        XCTAssertEqual(names(in: folder), [copy.lastPathComponent])
        XCTAssertEqual(
            names(in: URL(fileURLWithPath: folder.path + "-2")),
            ["build-info.txt", build.recipe.fileName()]
        )
    }

    /// It was too young when this build began.
    func testAnAbandonedCopyDoesNotTakeTheFolder() throws {
        let build = self.build(), folder = build.recipe.destinationDirectory
        Paths.ensure(folder)
        let copy = FileTools.copy(of: folder.appendingPathComponent("map.img"))
        try Data().write(to: copy)
        try FileDates.setModified(copy, to: Date().addingTimeInterval(-.day))
        try collect(compiled(build, groups: ["a"], holding: "img"), build)
        XCTAssertEqual(names(in: folder), ["build-info.txt", build.recipe.fileName()])
    }

    func testTheBaseCampFolderLandsWithTheCardFile() throws {
        let build = self.build()
        var map = try compiled(build, groups: ["a"], holding: "img")
        let bundle = build.recipe.workDirectory.appendingPathComponent("build/made.gmap", isDirectory: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        try Data("xml".utf8).write(to: bundle.appendingPathComponent("Info.xml"))
        map.gmap = bundle
        try collect(map, build)
        XCTAssertEqual(
            names(in: build.recipe.destinationDirectory),
            ["build-info.txt", build.recipe.gmapName, build.recipe.fileName()].sorted()
        )
    }

    /// It may be the folder of a build running now.
    func testAFolderAnotherBuildHoldsIsLeftToIt() throws {
        let build = self.build()
        let first = build.recipe.destinationDirectory
        try FileManager.default.createDirectory(at: first, withIntermediateDirectories: true)
        try Data().write(to: first.appendingPathComponent("earlier.img"))
        let second = first.deletingLastPathComponent().appendingPathComponent(first.lastPathComponent + "-2")
        Paths.ensure(Paths.locks)
        let held = try XCTUnwrap(HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: second)))
        try collect(compiled(build, groups: ["a"], holding: "img"), build)
        withExtendedLifetime(held) {}
        XCTAssertEqual(names(in: second), [], "left to the build that holds it")
        XCTAssertEqual(names(in: URL(fileURLWithPath: first.path + "-3")), ["build-info.txt", build.recipe.fileName()])
    }

    func testAFailedPlacingLeavesNoEmptyFolder() throws {
        let build = self.build()
        var map = try compiled(build, groups: ["a"], holding: "img")
        try FileManager.default.removeItem(
            at: build.recipe.workDirectory.appendingPathComponent("build/a/gmapsupp.img")
        )
        map.gmap = build.recipe.workDirectory.appendingPathComponent("build/never-made.gmap")
        XCTAssertThrowsError(try collect(map, build))
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.recipe.destinationDirectory.path))
    }

    func testABuildWithNoOutputLeavesNoFolder() throws {
        let build = self.build()
        XCTAssertThrowsError(try collect(CompiledMap(), build)) {
            guard case BuildError.noOutput = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: build.recipe.destinationDirectory.path))
        XCTAssertEqual(build.recipe.freeDestinationOnDisk, build.recipe.destinationDirectory)
    }

    private func build() -> BuildContext {
        let out = root.appendingPathComponent("out", isDirectory: true)
        return PipelineFixture.context(workRoot: root.appendingPathComponent("work", isDirectory: true)) {
            $0.outputDirectory = out
        }
    }

    private func compiled(_ build: BuildContext, groups: [String], holding text: String) throws -> CompiledMap {
        CompiledMap(
            cards: try groups.map { group in
                let folder = build.recipe.workDirectory.appendingPathComponent("build/\(group)", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let card = folder.appendingPathComponent("gmapsupp.img")
                try Data(text.utf8).write(to: card)
                return card
            }
        )
    }

    @discardableResult
    private func collect(_ map: CompiledMap, _ build: BuildContext) throws -> [BuildOutput] {
        try CollectStage(context: build, work: WorkFolder(build)).run(map)
    }

    private func names(in folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }
}
