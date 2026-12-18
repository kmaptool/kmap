#if !os(Windows)
import XCTest

@testable import kmap

final class InstalledToolsTests: InstallTestCase {
    private func row(_ id: ToolID, _ toolchain: Toolchain) throws -> ToolStatus {
        try XCTUnwrap(toolchain.status().first { $0.id == id })
    }

    func testAPatchedJarWithoutItsMarkerIsNoStockJar() throws {
        try zip(["some.class": ""], to: MkgmapPatch.jar)
        XCTAssertNil(toolchain.mkgmapSearch.stock(of: ["7"]))
        try stock()
        XCTAssertEqual(toolchain.mkgmapSearch.stock(of: ["7"]), MkgmapRelease.jar)
    }

    func testAPatchedJarOfAnyNameIsNoStockJar() throws {
        let renamed = folder.appendingPathComponent("renamed.jar")
        try zip([PatchMarker.name: "patch-version: 1\n"], to: renamed)
        settings.overrideForRun { $0.mkgmapJar = renamed.path }
        XCTAssertNil(toolchain.mkgmapSearch.stock(of: ["7"]))
    }

    /// `--version` works, and its classes would not load.
    func testAPatchTooNewForTheJavaGivesWayToTheStockJarAndIsShown() throws {
        useJava(try jdk())
        try stock()
        try patched("patch-version: \(MkgmapPatch.version)\nclass-release: 25\n")
        let toolchain = toolchain
        XCTAssertEqual(toolchain.findMkgmap()?.url, MkgmapRelease.jar)
        XCTAssertTrue(toolchain.patchIsStale)
        XCTAssertFalse(toolchain.mkgmapIsPatched)
        let patch = try row(.patch, toolchain)
        XCTAssertFalse(patch.isReady)
        XCTAssertTrue(patch.removable)
        XCTAssertEqual(patch.note, t("built for a newer Java — kmap rebuilds it at the next start or build"))
    }

    func testThePatchIsShownAsItIs() throws {
        useJava(try jdk())
        try stock()
        XCTAssertEqual(try row(.patch, toolchain).note, t("without it tiles meet on a line and it shows"))
        XCTAssertFalse(try row(.patch, toolchain).removable)
        try patched("patch-version: 2\n")
        XCTAssertEqual(
            try row(.patch, toolchain).note,
            t("an older patch — kmap rebuilds it at the next start or build")
        )
        try patched(PatchMarker.text(revision: "7", release: 21))
        let current = try row(.patch, toolchain)
        XCTAssertTrue(current.isReady)
        XCTAssertNil(current.note)
        XCTAssertEqual(current.version, t("applied (v%d)", MkgmapPatch.version))
    }

    func testThePatchOverriddenByTheSettingsSaysSo() throws {
        useJava(try jdk())
        let jar = try stock(in: folder.appendingPathComponent("elsewhere"))
        settings.overrideForRun { $0.mkgmapJar = jar.path }
        let note = t("builds use mkgmap.jar from the settings — clear that path to use the patch")
        XCTAssertEqual(try row(.patch, toolchain).note, note)
        XCTAssertFalse(try row(.patch, toolchain).removable)
        for release in [21, 25] {
            try patched(PatchMarker.text(revision: "7", release: release))
            let patch = try row(.patch, toolchain)
            XCTAssertFalse(patch.isReady)
            XCTAssertEqual(patch.note, note)
            XCTAssertTrue(patch.removable)
        }
        try stock()
        settings.overrideForRun { $0.mkgmapJar = MkgmapPatch.jar.path }
        XCTAssertEqual(
            try row(.patch, toolchain).note,
            t("built for a newer Java — kmap rebuilds it at the next start or build"),
            "the patched jar itself"
        )
    }

    func testAnInterruptedReplacementIsSettledFirst() throws {
        useJava(try jdk())
        try stock()
        try patched("patch-version: 1\n")
        try FileTools.move(MkgmapPatch.jar, to: FileTools.setAside(MkgmapPatch.jar))
        XCTAssertTrue(toolchain.patchIsStale)
    }

    func testAnInvalidatedReportIsMadeAgain() throws {
        useJava(try jdk())
        let toolchain = toolchain
        XCTAssertFalse(try row(.mkgmap, toolchain).isReady)
        try stock()
        XCTAssertFalse(try row(.mkgmap, toolchain).isReady, "kept")
        toolchain.invalidate()
        XCTAssertTrue(try row(.mkgmap, toolchain).isReady)
    }

    func testAJavaNamedInTheSettingsIsNotPassedOverForANewerOne() throws {
        try script("echo 'openjdk version \"99\"' >&2", at: OwnJava.home.appendingPathComponent("jdk-99/bin/java"))
        let named = try jdk()
        useJava(named)
        XCTAssertEqual(toolchain.findJava()?.path, named.path)
        settings.overrideForRun { $0.javaBinary = "" }
        XCTAssertEqual(toolchain.findJava()?.major, 99, "a found one is")
    }

    /// WSL1.
    func testAJavaThatStartsOnlyWithAnOptionIsFoundWithIt() throws {
        let java = folder.appendingPathComponent("java")
        try script(
            """
            case "$*" in
                *-UseCompressedClassPointers*) echo 'openjdk version "21"' >&2 ;;
                *) echo 'Error occurred during initialization of VM'; exit 1 ;;
            esac
            """,
            at: java
        )
        XCTAssertEqual(JavaProbe.runtime(at: java.path)?.options, ["-XX:-UseCompressedClassPointers"])
        XCTAssertNil(JavaProbe.runtime(at: java.path, compilerNeeded: true))
    }

    /// Builds pass over such a path too.
    func testAPathOfTheSettingsThatIsNoMkgmapDoesNotHideTheStockJar() throws {
        try stock()
        let junk = folder.appendingPathComponent("junk.jar")
        try FileTools.write("no jar", to: junk)
        for path in [junk.path, folder.path, "   "] {
            settings.overrideForRun { $0.mkgmapJar = path }
            XCTAssertEqual(toolchain.mkgmapSearch.stock(of: ["7"]), MkgmapRelease.jar, path)
        }
        XCTAssertNil(toolchain.mkgmapSearch.configured)
    }

    func testAFailedRenewalIsOnTheRow() throws {
        try patched("patch-version: 1\n")
        let row = PatchRow(
            mkgmap: MkgmapJar(url: MkgmapPatch.jar, version: ""),
            use: .inUse,
            isOverridden: false,
            runtime: 21,
            canCompile: true,
            failure: "javac exited with code 1\n  error: 1"
        )
        XCTAssertEqual(
            row.status.note,
            t("rebuild failed: %@ — next attempt at the next start, or Enter here", "javac exited with code 1")
        )
    }

    /// The error of Java has the name in it: "Invalid or corrupt jarfile .../mkgmap.jar".
    func testABrokenJarIsNoMkgmap() throws {
        let java = folder.appendingPathComponent("broken/java")
        try script("echo \"Error: Invalid or corrupt jarfile $2\"; echo 'openjdk version \"21\"'", at: java)
        useJava(java)
        Paths.ensure(MkgmapRelease.folder)
        try FileTools.write("cut", to: MkgmapRelease.jar)
        XCTAssertNil(toolchain.findMkgmap())
        XCTAssertNil(toolchain.mkgmapSearch.stock(of: ["7"]))
    }

    func testAMkgmapGoneSinceItWasFoundIsLookedForAgain() throws {
        useJava(try jdk())
        try stock()
        try patched(PatchMarker.text(revision: "7", release: 21))
        let toolchain = toolchain
        XCTAssertEqual(toolchain.findMkgmap()?.url, MkgmapPatch.jar)
        try FileTools.remove(MkgmapPatch.jar)
        XCTAssertEqual(toolchain.findMkgmap()?.url, MkgmapRelease.jar)
    }

    func testAnOverriddenPatchIsNotRenewed() throws {
        useJava(try jdk())
        try patched("patch-version: 1\n")
        XCTAssertTrue(toolchain.patchIsStale)
        let jar = try stock(in: folder.appendingPathComponent("elsewhere"))
        settings.overrideForRun { $0.mkgmapJar = jar.path }
        XCTAssertFalse(toolchain.patchIsStale)
    }

    func testKmapsOwnPatchedJarInTheSettingsIsRenewedAsWell() throws {
        useJava(try jdk())
        try stock()
        try patched("patch-version: 1\n")
        let link = folder.appendingPathComponent("link.jar")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: MkgmapPatch.jar)
        for path in [MkgmapPatch.jar.path, link.path] {
            settings.overrideForRun { $0.mkgmapJar = path }
            XCTAssertTrue(toolchain.patchIsStale, path)
        }
    }

    /// With its marker or without, as a file that is no zip.
    func testADamagedPatchIsRenewedAndShown() throws {
        let java = folder.appendingPathComponent("picky/java")
        try script(
            "case \"$*\" in *patched*) exit 1 ;; *--version) echo 'Mkgmap version 7' ;; *) echo 'version \"21\"' ;; esac",
            at: java
        )
        useJava(java)
        try stock()
        try patched(PatchMarker.text(revision: "7", release: 21))
        for _ in 0..<2 {
            XCTAssertTrue(toolchain.patchIsStale)
            let patch = try row(.patch, toolchain)
            XCTAssertFalse(patch.isReady)
            XCTAssertTrue(patch.isUnused)
            XCTAssertTrue(patch.removable)
            try FileTools.write("cut", to: MkgmapPatch.jar)
        }
    }

    func testAJarOfTheSettingsForANewerJavaIsPassedOver() throws {
        useJava(try jdk())
        try stock()
        let newer = folder.appendingPathComponent("newer.jar")
        try zip([PatchMarker.name: PatchMarker.text(revision: "7", release: 25)], to: newer)
        settings.overrideForRun { $0.mkgmapJar = newer.path }
        XCTAssertEqual(toolchain.findMkgmap()?.url, MkgmapRelease.jar)
    }

    func testAJavaOfTheSettingsThatDoesNotRunIsOnTheRow() throws {
        settings.overrideForRun { $0.javaBinary = "/nowhere/java" }
        // With no other Java, how to get one follows.
        let note = try XCTUnwrap(try row(.java, toolchain).note)
        XCTAssertTrue(note.hasPrefix(t("java from the settings does not work — not used")), note)
    }

    func testTheJarThePatchCanBeBuiltFromGoesBeforeAnother() throws {
        try stock()
        let other = folder.appendingPathComponent("other.jar")
        try zip(["mkgmap-version.properties": "svn.version: 6\n"], to: other)
        settings.overrideForRun { $0.mkgmapJar = other.path }
        XCTAssertEqual(toolchain.mkgmapSearch.stock(of: ["7"]), MkgmapRelease.jar)
        XCTAssertEqual(toolchain.mkgmapSearch.stock(of: ["9"])?.path, other.path)
    }

    /// The path stays in the settings, and is not the one in use.
    func testAPathOfTheSettingsThatIsNotUsedIsOnTheRow() throws {
        useJava(try jdk())
        try stock()
        XCTAssertNil(try row(.mkgmap, toolchain).note)
        settings.overrideForRun { $0.mkgmapJar = "/nowhere/mkgmap.jar" }
        let mkgmap = try row(.mkgmap, toolchain)
        XCTAssertTrue(mkgmap.isReady)
        XCTAssertEqual(mkgmap.note, t("mkgmap.jar from the settings does not work — not used"))
    }

    /// kmap can have installed unzip meanwhile.
    func testTheArchiverIsLookedForAgainAfterAnInstall() throws {
        Archive.forget()
        XCTAssertNil(Archive.remembered { nil })
        toolchain.invalidate()
        XCTAssertTrue(Archive.isAvailable)
    }

    /// A 2nd run takes time, and may answer otherwise where Java is being replaced.
    func testJavaIsRunOncePerSearch() throws {
        let java = folder.appendingPathComponent("jdk/bin/java"), runs = folder.appendingPathComponent("runs")
        try script("echo run >> '\(runs.path)'; echo 'openjdk version \"21.0.1\"' >&2", at: java)
        useJava(java)
        XCTAssertEqual(toolchain.findJava()?.path, java.path)
        XCTAssertEqual(try text(runs), "run\n")
    }

    func testAJavaSetAsideByAnInstallCutShortIsPutBack() throws {
        let java = OwnJava.home.appendingPathComponent("bin/java")
        try script("echo 'openjdk version \"99.0.1\"' >&2", at: java)
        try FileTools.move(OwnJava.home, to: FileTools.setAside(OwnJava.home))
        XCTAssertEqual(toolchain.findJava()?.path, java.path)
    }

    func testWithNoJavaThereIsNoPatchToRenew() throws {
        useJava(try jdk())
        try patched(PatchMarker.text(revision: "7", release: 99))
        let toolchain = toolchain
        XCTAssertTrue(toolchain.patchIsStale)
        useJava(folder.appendingPathComponent("nowhere"))
        toolchain.invalidate()
        guard toolchain.findJava() == nil else { throw XCTSkip("this machine has Java") }
        XCTAssertFalse(toolchain.patchIsStale)
    }

    func testAnInvalidatedToolchainLooksForTheCompilerAgain() throws {
        useJava(try jdk())
        let toolchain = toolchain
        XCTAssertEqual(toolchain.findJavaKit()?.major, 21)
        useJava(try jdk("25.0.1", in: "newer"))
        XCTAssertEqual(toolchain.findJavaKit()?.major, 21)
        toolchain.invalidate()
        XCTAssertEqual(toolchain.findJavaKit()?.major, 25)
    }

    func testARuntimeWithoutACompilerIsReadyAndSaysWhatItLacks() throws {
        useJava(try jdk(compiler: false))
        let toolchain = toolchain
        guard toolchain.findJavaKit() == nil else { throw XCTSkip("this machine has a JDK") }
        let java = try row(.java, toolchain)
        XCTAssertTrue(java.isReady)
        XCTAssertEqual(java.note, t("a runtime without javac — only the seam patch needs more"))
        XCTAssertEqual(java.moreToInstall, java.installable)
    }

    func testMkgmapNeedsJavaFirst() throws {
        useJava(folder.appendingPathComponent("nowhere"))
        let toolchain = toolchain
        guard toolchain.findJava() == nil else { throw XCTSkip("this machine has Java") }
        let mkgmap = try row(.mkgmap, toolchain)
        XCTAssertEqual(mkgmap.note, t("needs Java first"))
        XCTAssertFalse(mkgmap.installable)
    }
}
#endif
