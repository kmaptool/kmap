import XCTest

@testable import kmap

/// Every readable field is kept, and an unreadable file is never overwritten.
final class SettingsSurvivalTests: XCTestCase {
    /// A stored file in an older shape, shortened.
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

    func testOneUnreadableFieldCostsOnlyThatField() throws {
        let settings = try XCTUnwrap(
            SettingsFile.decode(Data(stored.utf8))?.settings,
            "the file should still be readable"
        )
        XCTAssertEqual(settings.profiles.map(\.name), ["Handheld", "Edge 1040"])
        XCTAssertEqual(settings.familyIDs.count, 2)
        XCTAssertEqual(settings.defaultStyleID, "typ:borrowed")
        XCTAssertEqual(settings.outputDirectory, "/Users/x/Garmin/kmap")
        XCTAssertEqual(settings.lastProfileID, "A")
        // The unknown key `poiZoomSteps` of the fixture is skipped.
        XCTAssertEqual(settings.profiles.first?.choices.contourInterval, 20)
    }

    /// A shift cannot be converted to a window without a style, so it is dropped.
    func testAPlanWrittenInAnOlderShapeStillReads() throws {
        let plan = try JSONDecoder().decode(
            ZoomPlan.self,
            from: Data(#"{"id":"p","name":"Mine","levelsID":"standard","shifts":{}}"#.utf8)
        )
        XCTAssertEqual(plan.name, "Mine")
        XCTAssertEqual(plan.levelsID, "standard")
        XCTAssertFalse(plan.movesAnything)
    }

    func testAFieldOfTheWrongTypeIsDroppedAlone() throws {
        let broken = """
            {"outputDirectory":"/Users/x/Garmin/kmap","downloadConnections":"lots",
             "profiles":[{"id":"A","name":"Kept","choices":{}}]}
            """
        let settings = try XCTUnwrap(SettingsFile.decode(Data(broken.utf8))).settings
        XCTAssertEqual(settings.profiles.map(\.name), ["Kept"])
        XCTAssertEqual(settings.outputDirectory, "/Users/x/Garmin/kmap")
        XCTAssertEqual(
            settings.downloadConnections,
            Settings.default.downloadConnections,
            "back to the default"
        )
    }

    /// 1 bad entry of a list or a table does not cost the others.
    func testAnEntryThatDoesNotReadIsDroppedAlone() throws {
        let broken = """
            {"profiles":[{"id":"A","name":"Kept","choices":{}},{"name":"No id","choices":{}},
                         {"id":"C","name":null,"choices":{}},{"id":"D","name":"Kept too","choices":{}}],
             "familyIDs":{"region-a":6300,"region-b":"6301","region-c":6302}}
            """
        let read = try XCTUnwrap(SettingsFile.decode(Data(broken.utf8)))
        XCTAssertFalse(read.isWhole)
        XCTAssertEqual(read.settings.profiles.map(\.id), ["A", "D"])
        XCTAssertEqual(read.settings.familyIDs, ["region-a": 6300, "region-c": 6302])
        XCTAssertEqual(SettingsFile.decode(Data(stored.utf8))?.isWhole, true, "an older file is not a damaged one")
    }

    func testRubbishReadsAsNothing() {
        XCTAssertNil(SettingsFile.decode(Data("not json at all".utf8)))
    }

    func testATestRunNeverWritesToTheRealSettings() {
        XCTAssertTrue(Paths.isATestRun)
        XCTAssertFalse(
            Paths.root.path.hasSuffix("/.kmap"),
            "a test run must not point at the user's own directory"
        )
        XCTAssertTrue(Paths.root.path.contains("kmap-tests"), Paths.root.path)
    }

    /// The TUI and the command line change the current file, not their own copy of it.
    func testTwoRunsSavingKeepEachOthersChangesAndIDs() {
        let tui = SettingsStore()
        let command = SettingsStore()
        let first = command.familyID(for: "two-runs-a-\(UUID().uuidString)")
        let second = tui.familyID(for: "two-runs-b-\(UUID().uuidString)")
        XCTAssertNotEqual(first, second)
        tui.update { $0.javaBinary = "" }
        XCTAssertTrue(SettingsStore().settings.familyIDs.values.contains(first), "the other run's id was lost")
    }

    /// An override lasts for the run; a family id allocated during it is saved.
    func testAnOverrideForTheRunNeverReachesTheFile() {
        let store = SettingsStore()
        let stored = store.settings.outputDirectory
        store.overrideForRun { $0.outputDirectory = "/tmp/kmap-one-off" }
        XCTAssertEqual(store.settings.outputDirectory, "/tmp/kmap-one-off", "this run sees it")

        let key = "override-test-\(UUID().uuidString.prefix(6))"
        let allocated = store.familyID(for: key)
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

    /// Reading repairs nothing, so every command reports it until a change is saved.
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

    /// The file is damaged by hand while this run has it read.
    func testAFileDamagedDuringTheRunIsKeptToo() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file), store = SettingsStore()
        let before = Set(FileTools.contents(of: Paths.root))
        addTeardownBlock {
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        try FileTools.write("not json", to: file)
        store.update { $0.javaBinary = "" }
        let copies = Set(FileTools.contents(of: Paths.root)).subtracting(before)
            .filter { $0.lastPathComponent.hasPrefix("settings.unreadable") }
        addTeardownBlock { copies.forEach(FileTools.removeIfPresent) }
        XCTAssertEqual(try copies.map { try String(contentsOf: $0, encoding: .utf8) }, ["not json"])
        XCTAssertNil(SettingsStore().damaged)
    }

    /// The profile that the run made for itself is changed, copied and named as one of the file.
    func testAChangeReachesTheFirstProfileOfAFileWithoutProfiles() throws {
        let file = Paths.settingsFile, kept = try? Data(contentsOf: file),
            before = Set(FileTools.contents(of: Paths.root))
        addTeardownBlock {
            for copy in Set(FileTools.contents(of: Paths.root)).subtracting(before)
            where copy.lastPathComponent.hasPrefix("settings.unreadable") { FileTools.removeIfPresent(copy) }
            FileTools.removeIfPresent(file)
            if let kept { try FileTools.write(kept, to: file) }
        }
        Paths.bootstrap()
        for content in ["{}", #"{"javaHeapGB":2}"#, #"{"profiles":"x"}"#, #"{"profiles":[{"name":3}]}"#, "junk", nil] {
            FileTools.removeIfPresent(file)
            if let content { try FileTools.write(content, to: file) }
            let store = SettingsStore(), first = try XCTUnwrap(store.settings.profiles.first)
            store.addProfile(named: "Two")
            var renamed = first
            renamed.name = "Main"
            _ = store.saveProfile(renamed)
            let read = SettingsStore().settings
            XCTAssertEqual(read.profiles.map(\.name), ["Main", "Two"], content ?? "no file")
            XCTAssertEqual(read.lastProfileID, first.id, content ?? "no file")
        }
    }

    /// Another kmap has put the file right in the meantime.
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
