import XCTest

@testable import kmap

final class SettingsStoreTests: XCTestCase {
    /// A file of an old version, shortened.
    private let stored = """
        {"outputDirectory":"/Users/x/Garmin/kmap",
         "defaultStyleID":"typ:borrowed",
         "familyIDs":{"child-region":6302,"parent-region":6311},
         "lastProfileID":"A",
         "profiles":[{"id":"A","name":"Handheld","choices":{"styleID":"typ:borrowed",
                      "contourInterval":20,"poiZoomSteps":3}},
                     {"id":"B","name":"Edge 1040","choices":{"styleID":"typ:borrowed"}}],
         "zoomPlans":[{"id":"p","name":"Mine","levelsID":"standard","shifts":{}}]}
        """

    func testATestRunNeverWritesToTheRealSettings() {
        XCTAssertTrue(TestRun.isOn)
        XCTAssertFalse(
            Paths.root.path.hasSuffix("/.kmap"),
            "a test run must not point at the user's own directory"
        )
        XCTAssertTrue(Paths.root.path.contains("kmap-tests"), Paths.root.path)
    }

    /// Not the copy in memory.
    func testTwoRunsSavingKeepEachOthersChangesAndIDs() {
        let tui = SettingsStore()
        let command = SettingsStore()
        let first = FamilyIDs(command).id(for: "two-runs-a-\(UUID().uuidString)")
        let second = FamilyIDs(tui).id(for: "two-runs-b-\(UUID().uuidString)")
        XCTAssertNotEqual(first, second)
        tui.update { $0.javaBinary = "" }
        XCTAssertTrue(SettingsStore().settings.familyIDs.values.contains(first), "the other run's id was lost")
    }

    /// An override is for 1 run, but a family id given in it is saved.
    func testAnOverrideForTheRunNeverReachesTheFile() {
        let store = SettingsStore()
        let stored = store.settings.outputDirectory
        store.overrideForRun { $0.outputDirectory = "/tmp/kmap-one-off" }
        XCTAssertEqual(store.settings.outputDirectory, "/tmp/kmap-one-off", "this run sees it")

        let key = "override-test-\(UUID().uuidString.prefix(6))"
        let allocated = FamilyIDs(store).id(for: key)
        addTeardownBlock { store.update { $0.familyIDs[key] = nil } }

        let reread = SettingsStore()
        XCTAssertEqual(reread.settings.outputDirectory, stored, "the file kept its own")
        XCTAssertEqual(reread.settings.familyIDs[key], allocated, "the durable change landed")
        XCTAssertEqual(
            store.settings.outputDirectory,
            "/tmp/kmap-one-off",
            "and the override still stands in this run after the save"
        )
    }

    /// Reading does not repair the file, so each command reports it until a change is saved.
    func testACommandTellsOfADamagedFileUntilAChangeIsSaved() async throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        let copy = Paths.root.appendingPathComponent("settings.unreadable.json")
        addTeardownBlock {
            FileTools.removeIfPresent(copy)
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        try FileTools.write("not json", to: file)
        var said: [String] = []
        for _ in 0..<2 { said.append(await CLICapture.awaiting { _ = await CLI.run(["profiles"]) }.error) }
        SettingsStore().update { $0.javaHeapGB = 7 }
        said.append(await CLICapture.awaiting { _ = await CLI.run(["profiles"]) }.error)
        let told = said.map { $0.components(separatedBy: "is damaged: settings that").count - 1 }
        XCTAssertEqual(told, [1, 1, 0], "\(said)")
        XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), "not json")
    }

    /// The file is damaged after it was read.
    func testAFileDamagedDuringTheRunIsKeptToo() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file), store = SettingsStore()
        let before = Set(FolderListing.contents(of: Paths.root))
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        try FileTools.write("not json", to: file)
        store.update { $0.javaBinary = "" }
        let copies = Set(FolderListing.contents(of: Paths.root)).subtracting(before)
            .filter { $0.lastPathComponent.hasPrefix("settings.unreadable") }
        addTeardownBlock { copies.forEach(FileTools.removeIfPresent) }
        XCTAssertEqual(try copies.map { try String(contentsOf: $0, encoding: .utf8) }, ["not json"])
        XCTAssertNil(SettingsStore().damaged)
    }

    /// The profile made in memory is changed, copied and renamed as one of the file.
    func testAChangeReachesTheFirstProfileOfAFileWithoutProfiles() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file),
            before = Set(FolderListing.contents(of: Paths.root))
        addTeardownBlock {
            for copy in Set(FolderListing.contents(of: Paths.root)).subtracting(before)
            where copy.lastPathComponent.hasPrefix("settings.unreadable") { FileTools.removeIfPresent(copy) }
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        for content in ["{}", #"{"javaHeapGB":2}"#, #"{"profiles":"x"}"#, #"{"profiles":[{"name":3}]}"#, "junk", nil] {
            FileTools.removeIfPresent(file)
            if let content { try FileTools.write(content, to: file) }
            let store = SettingsStore(), first = try XCTUnwrap(store.settings.profiles.first)
            ProfileStore(store).add(named: "Two")
            var renamed = first
            renamed.name = "Main"
            _ = ProfileStore(store).save(renamed)
            let read = SettingsStore().settings
            XCTAssertEqual(read.profiles.map(\.name), ["Main", "Two"], content ?? "no file")
            XCTAssertEqual(read.lastProfileID, first.id, content ?? "no file")
        }
    }

    /// Another kmap has repaired the file.
    func testAFileMadeWholeByAnotherRunIsNoLongerCalledDamaged() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file)
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        try FileTools.write("not json", to: file)
        let store = SettingsStore()
        XCTAssertEqual(store.damaged, file)
        try FileTools.write("{}", to: file)
        store.update { $0.javaBinary = "" }
        XCTAssertNil(store.damaged)
    }
}
