import XCTest

@testable import kmap

final class ProfilesCommandTests: XCTestCase {
    private var store: SettingsStore!

    override func setUp() {
        super.setUp()
        store = SettingsStore()
        let profiles = store.settings.profiles
        let last = store.settings.lastProfileID
        addTeardownBlock { [store] in
            store?.update {
                $0.profiles = profiles; $0.lastProfileID = last
            }
        }
        store.update {
            $0.profiles = [BuildProfile(id: "one", name: "Handheld")]
            $0.lastProfileID = "one"
        }
    }

    private func run(_ arguments: [String]) -> (code: Int32, out: String, error: String) {
        var code: Int32 = 0
        let captured = CLICapture.of {
            code = ProfilesCommand(arguments: arguments).run()
        }
        return (code, captured.out, captured.error)
    }

    func testNewCreatesAProfileFromBuildOptions() {
        let made = run(["new", "Watch", "--interval=25", "--no-dem", "--labels=ru"])
        XCTAssertEqual(made.code, 0, made.error)
        let fresh = SettingsStore()
        let watch = try? XCTUnwrap(ProfileStore(fresh).all.first { $0.name == "Watch" })
        XCTAssertEqual(watch?.choices.contourInterval, 25)
        XCTAssertEqual(watch?.choices.demLayer, false)
        XCTAssertEqual(watch?.choices.labelLanguageID, "ru")
    }

    func testNewRefusesATakenName() {
        XCTAssertEqual(
            run(["new", "handheld"]).code,
            2,
            "matching is case-insensitive, like --profile"
        )
    }

    func testSetChangesOnlyWhatItIsGiven() {
        _ = run(["set", "Handheld", "--interval=50", "--format=gmap"])
        let held = ProfileStore(SettingsStore()).all.first { $0.name == "Handheld" }
        XCTAssertEqual(held?.choices.contourInterval, 50)
        XCTAssertEqual(held?.choices.format, "gmap")
        XCTAssertEqual(
            held?.choices.demLayer,
            BuildChoices().demLayer,
            "an unnamed field keeps its value"
        )
    }

    /// Both read the settings before either writes.
    func test2ChangesAtOnceAreBothKept() {
        let commands = ["--interval=40", "--no-dem"].map { ProfilesCommand(arguments: ["set", "Handheld", $0]) }
        for command in commands { _ = CLICapture.of { XCTAssertEqual(command.run(), 0) } }
        let choices = ProfileStore(SettingsStore()).profile("one")?.choices
        XCTAssertEqual(choices?.contourInterval, 40)
        XCTAssertEqual(choices?.demLayer, false)
    }

    func testAProfileDeletedMeanwhileIsNotBroughtBack() {
        XCTAssertEqual(run(["new", "Watch"]).code, 0)
        let late = [["set", "Watch", "--interval=40"], ["rename", "Watch", "Wrist"], ["use", "Watch"]]
            .map(ProfilesCommand.init)
        XCTAssertEqual(run(["delete", "Watch"]).code, 0)
        for command in late {
            let written = CLICapture.of { XCTAssertEqual(command.run(), CLIExit.refused) }
            XCTAssertEqual(written.error, "profile not found: \"Watch\" — see `kmap profiles`\n")
        }
        XCTAssertEqual(ProfileStore(SettingsStore()).all.map(\.name), ["Handheld"])
    }

    func testATypoRefusesTheWholeChange() {
        let refused = run(["set", "Handheld", "--intreval=50"])
        XCTAssertEqual(refused.code, 2)
        XCTAssertTrue(refused.error.contains("--intreval"), refused.error)
        XCTAssertEqual(
            ProfileStore(SettingsStore()).all.first { $0.name == "Handheld" }?
                .choices.contourInterval,
            BuildChoices().contourInterval,
            "nothing may change when anything was refused"
        )
    }

    func testAPerBuildFlagIsRefusedWithAWordToThatEffect() {
        let refused = run(["set", "Handheld", "--out=/tmp/x"])
        XCTAssertEqual(refused.code, 2)
        XCTAssertTrue(refused.error.contains("belongs to one build"), refused.error)
    }

    func testCopyAndRenameAndDelete() {
        XCTAssertEqual(run(["copy", "Handheld", "Bike"]).code, 0)
        XCTAssertEqual(run(["rename", "Bike", "Edge"]).code, 0)
        var fresh = SettingsStore()
        XCTAssertTrue(ProfileStore(fresh).all.contains { $0.name == "Edge" })
        XCTAssertEqual(run(["delete", "Edge"]).code, 0)
        fresh = SettingsStore()
        XCTAssertFalse(ProfileStore(fresh).all.contains { $0.name == "Edge" })
    }

    func testTheLastProfileCannotBeDeleted() {
        let refused = run(["delete", "Handheld"])
        XCTAssertEqual(refused.code, 2)
        XCTAssertTrue(refused.error.contains("last profile"), refused.error)
        XCTAssertEqual(ProfileStore(SettingsStore()).all.count, 1)
    }

    func testUseDecidesWhatTheInterfaceOpensOn() {
        _ = run(["new", "Watch"])
        XCTAssertEqual(run(["use", "Watch"]).code, 0)
        XCTAssertEqual(ProfileStore(SettingsStore()).current.name, "Watch")
    }

    func testShowAndAnUnknownVerbAndAMissingName() {
        XCTAssertEqual(run(["show", "Handheld"]).code, 0)
        XCTAssertEqual(run(["show", "Nowhere"]).code, 2)
        XCTAssertEqual(run(["frobnicate"]).code, 2)
    }

    func testRenamingToACaseChangeOfItsOwnNameIsAllowed() {
        XCTAssertEqual(
            run(["rename", "Handheld", "handheld"]).code,
            0,
            "a clash with itself is no clash"
        )
        XCTAssertEqual(ProfileStore(SettingsStore()).all.first?.name, "handheld")
    }

    func testHideValidatesItsIds() {
        let refused = run(["set", "Handheld", "--hide=power-tower,nonsense-id"])
        XCTAssertEqual(refused.code, 2)
        XCTAssertTrue(refused.error.contains("nonsense-id"), refused.error)
        XCTAssertEqual(run(["set", "Handheld", "--hide=power-tower"]).code, 0)
        XCTAssertEqual(
            ProfileStore(SettingsStore()).all.first { $0.name == "Handheld" }?
                .choices.hiddenFeatures,
            ["power-tower"]
        )
    }

    func testAMissingNameShowsTheUsage() {
        for (line, usage) in [
            (["show"], "show <name>"), (["new", "--no-dem"], "new <name> [build options]"),
            (["set"], "set <name> [build options]"), (["copy", "Handheld"], "copy <name> <new-name>"),
            (["rename", "Handheld"], "rename <name> <new-name>"), (["delete"], "delete <name>"), (["use"], "use <name>")
        ] {
            let made = run(line)
            XCTAssertEqual(made.code, CLIExit.refused, line[0])
            XCTAssertEqual(made.error, "usage: kmap profiles \(usage)\n")
        }
        XCTAssertEqual(run(["use", "Bike"]).error, "profile not found: \"Bike\" — see `kmap profiles`\n")
        XCTAssertEqual(run(["set", "Handheld", "x"]).error, "unexpected argument for kmap profiles: x\n")
    }

    func testAWordTooManyIsRefused() {
        for line in [
            ["show", "Handheld", "x"], ["delete", "Handheld", "x"], ["use", "Handheld", "x"],
            ["copy", "Handheld", "A", "B"], ["rename", "Handheld", "A", "B"]
        ] {
            let made = run(line)
            XCTAssertEqual(made.code, CLIExit.refused, line[0])
            XCTAssertTrue(made.error.hasPrefix("unexpected argument for kmap profiles \(line[0]): "), made.error)
        }
        XCTAssertEqual(run(["--bogus"]).error, "unknown option for kmap profiles: --bogus\n")
        XCTAssertEqual(ProfileStore(SettingsStore()).all.map(\.name), ["Handheld"])
    }

    func testABlankNameIsRefusedAndSpacesAroundOneAreCut() {
        for line in [["new", " "], ["copy", "Handheld", ""], ["rename", "Handheld", "  "]] {
            XCTAssertEqual(run(line).error, "the profile name is blank\n", line[0])
        }
        for line in [["new", " --foo"], ["copy", "Handheld", " --foo"], ["rename", "Handheld", " --foo"]] {
            XCTAssertEqual(run(line).error, "a profile name cannot start with --\n", line[0])
        }
        XCTAssertEqual(run(["new", " handheld "]).code, CLIExit.refused, "taken, spaces or not")
        XCTAssertEqual(run(["new", " Watch "]).code, 0)
        XCTAssertNotNil(ProfileStore(SettingsStore()).profile(named: "watch"))
    }

    func testANewProfileHasTheDefaultStyle() {
        let stored = store.settings.defaultStyleID
        addTeardownBlock { [store] in store?.update { $0.defaultStyleID = stored } }
        store.update { $0.defaultStyleID = "opentopomap" }
        XCTAssertEqual(run(["new", "Watch"]).code, 0)
        XCTAssertEqual(ProfileStore(SettingsStore()).profile(named: "Watch")?.choices.styleID, "opentopomap")
    }

    func testAChangeThatIsNotSavedIsAFailure() throws {
        XCTAssertEqual(run(["new", "Bike"]).code, 0)
        let file = Paths.settingsFile, kept = try Data(contentsOf: file)
        defer {
            FileTools.removeIfPresent(file)
            try? FileTools.write(kept, to: file)
        }
        for line in [
            ["new", "Watch"], ["set", "Handheld", "--interval=50"], ["copy", "Handheld", "Watch"],
            ["rename", "Handheld", "Watch"], ["use", "Bike"], ["delete", "Bike"]
        ] {
            FileTools.removeIfPresent(file)
            try FileTools.write(kept, to: file)
            let command = ProfilesCommand(arguments: line)
            // A folder in its place cannot be written over.
            FileTools.removeIfPresent(file)
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
            var code: Int32 = 0
            let written = CLICapture.of { code = command.run() }
            XCTAssertEqual(code, 1, line[0])
            XCTAssertTrue(written.error.hasPrefix("could not save the profiles: "), written.error)
            XCTAssertEqual(written.out, "", line[0])
        }
    }
}
