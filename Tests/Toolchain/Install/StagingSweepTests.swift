import XCTest

@testable import kmap

final class StagingSweepTests: XCTestCase {
    func testWhatAKilledInstallLeftGoesAndNothingElse() throws {
        let (tools, locks) = (try scratchFolder(), try scratchFolder())
        let own = [
            "jdk-unpack-1a2b3c4d", "unpack-1A2B3C4D", "mkgmap-patch-1a2b3c4d", "jdk-download-OpenJDK25U.tar.gz",
            "mkgmap-download-mkgmap-r4924.zip"
        ]
        // Of a person, in use, or to be gone on with.
        let kept = [
            "OpenJDK-mine", "OpenJDK25U.tar.gz", "jdk", "jdk-download-OpenJDK25U.tar.gz.layout",
            "jdk-download-OpenJDK25U.tar.gz.part0", "mkgmap", "mkgmap-new-one", "mkgmap-patch-of-mine",
            "mkgmap-r4919", "mkgmap-r4924.zip", "mkgmap.new", "sea-latest.zip", "unpack-2026", "venv"
        ]
        let names = own + kept
        for name in names {
            try FileManager.default.createDirectory(
                at: tools.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        var installs = [InstallLock.java, .mkgmap].map { HeldLock(trying: locks.appendingPathComponent($0.rawValue)) }
        XCTAssertTrue(installs.allSatisfy { $0 != nil })
        StagingSweep.run(in: tools, locks: locks)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path).count, names.count)

        installs = []
        StagingSweep.run(in: tools, locks: locks)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path).sorted(), kept)
    }

    #if !os(Windows)
    func testAToolsFolderOnAnotherDiskIsSweptToo() throws {
        let tools = try scratchFolder(), link = try scratchFolder().appendingPathComponent("tools")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: tools)
        for name in ["jdk-download-OpenJDK25U.tar.gz", "sea-latest.zip"] {
            try FileTools.write("x", to: tools.appendingPathComponent(name))
        }
        StagingSweep.run(in: link, locks: try scratchFolder())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path), ["sea-latest.zip"])
    }
    #endif

    /// It is no install's: a held lock refuses only a rename.
    func testWhatWasDiscardedGoesWhileTheLocksAreHeld() throws {
        let (tools, locks) = (try scratchFolder(), try scratchFolder())
        let discarded = tools.appendingPathComponent("discarded-1a2b3c4d/bin", isDirectory: true)
        try FileManager.default.createDirectory(at: discarded, withIntermediateDirectories: true)
        let installs = [InstallLock.java, .mkgmap].map { HeldLock(trying: locks.appendingPathComponent($0.rawValue)) }
        withExtendedLifetime(installs) { StagingSweep.run(in: tools, locks: locks) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path), [])
    }

    /// Without its lock file the lock is not held, and the folder may be an install's.
    func testNothingIsTakenWhereTheLockCannotBeHeld() throws {
        let tools = try scratchFolder()
        let locks = try scratchFolder().appendingPathComponent("a file")
        try Data().write(to: locks)
        try FileManager.default.createDirectory(
            at: tools.appendingPathComponent("jdk-unpack-1a2b3c4d"),
            withIntermediateDirectories: true
        )
        StagingSweep.run(in: tools, locks: locks)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path), ["jdk-unpack-1a2b3c4d"])
    }

    func testATwoStepSwapCutInTheMiddleIsSettled() throws {
        let tools = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-tools-\(UUID().uuidString)"
        )
        defer { try? FileManager.default.removeItem(at: tools) }
        let mkgmap = tools.appendingPathComponent("mkgmap", isDirectory: true)
        try FileManager.default.createDirectory(at: mkgmap, withIntermediateDirectories: true)
        try Data("patched".utf8).write(to: mkgmap.appendingPathComponent("mkgmap-patched.jar.kmap-old"))
        try Data("half".utf8).write(to: mkgmap.appendingPathComponent("mkgmap-patched.jar.1A2B3C4D.kmap-new"))
        try Data("new".utf8).write(to: mkgmap.appendingPathComponent("mkgmap-patched.jar"))
        let jdk = tools.appendingPathComponent("jdk.kmap-old", isDirectory: true)
        try FileManager.default.createDirectory(at: jdk, withIntermediateDirectories: true)
        try Data().write(to: jdk.appendingPathComponent("release"))

        ToolSwap.settleInterrupted(in: tools)

        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: tools.path)), ["jdk", "mkgmap"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: tools.appendingPathComponent("jdk/release").path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: mkgmap.path), ["mkgmap-patched.jar"])
        XCTAssertEqual(try Data(contentsOf: mkgmap.appendingPathComponent("mkgmap-patched.jar")), Data("new".utf8))
    }

    /// The new libraries with the old jar, or no jar at all, would pass for an installed tool.
    func testASwapOfAJarAndItsLibrariesIsSettledAsOne() throws {
        let tools = try scratchFolder(), mkgmap = tools.appendingPathComponent("mkgmap", isDirectory: true)
        for name in ["lib", "lib.kmap-old"] { Paths.ensure(mkgmap.appendingPathComponent(name)) }
        try FileTools.write("new", to: mkgmap.appendingPathComponent("lib/new.jar"))
        try FileTools.write("old", to: mkgmap.appendingPathComponent("lib.kmap-old/old.jar"))
        try FileTools.write("old", to: mkgmap.appendingPathComponent("mkgmap.jar.kmap-old"))
        ToolSwap.settleInterrupted(in: tools)
        XCTAssertEqual(Set(FileTools.contents(of: mkgmap).map(\.lastPathComponent)), ["lib", "mkgmap.jar"])
        XCTAssertEqual(
            FileTools.contents(of: mkgmap.appendingPathComponent("lib")).map(\.lastPathComponent),
            ["old.jar"]
        )
    }

    /// They are of both jars, though only 1 of them was being replaced.
    func testTheLibrariesGoBackWithTheJarThatDidNotArrive() throws {
        let tools = try scratchFolder(), mkgmap = tools.appendingPathComponent("mkgmap", isDirectory: true)
        for (name, text) in [
            ("lib/a", "new"), ("lib.kmap-old/a", "old"), ("mkgmap-patched.jar.kmap-old", "old"), ("mkgmap.jar", "own")
        ] {
            let file = mkgmap.appendingPathComponent(name)
            Paths.ensure(file.deletingLastPathComponent())
            try FileTools.write(text, to: file)
        }
        ToolSwap.settleInterrupted(in: tools)
        for (name, text) in [("lib/a", "old"), ("mkgmap-patched.jar", "old"), ("mkgmap.jar", "own")] {
            XCTAssertEqual(try String(contentsOf: mkgmap.appendingPathComponent(name), encoding: .utf8), text, name)
        }
        XCTAssertEqual(FileTools.contents(of: mkgmap).count, 3)
    }

    /// Or the next run would take the set for one put in place, and remove the old ones left.
    func testASetPutBackHalfwayIsStillToBePutBack() throws {
        let folder = try scratchFolder(), there = folder.appendingPathComponent("lib"),
            missing = folder.appendingPathComponent("a.jar")
        for file in [there, FileTools.setAside(there), FileTools.setAside(missing)] {
            try FileTools.write(file.lastPathComponent, to: file)
        }
        #if canImport(Darwin)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: there.path)
        FileTools.settleSetAside(of: [missing, there])
        XCTAssertFalse(FileTools.exists(missing), "nothing more goes back after a failure")
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: there.path)
        #endif
        FileTools.settleSetAside(of: [missing, there])
        for file in [missing, there] {
            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), FileTools.setAside(file).lastPathComponent)
        }
        XCTAssertEqual(FileTools.contents(of: folder).count, 2)
    }

    func testAPersonsOldFolderStays() throws {
        let tools = try scratchFolder()
        let names = ["mkgmap", "mkgmap/lib", "mkgmap/lib.old", "mkgmap.old", "jdk.old", "venv.kmap-old"]
        for name in names { Paths.ensure(tools.appendingPathComponent(name)) }
        ToolSwap.settleInterrupted(in: tools)
        XCTAssertEqual(names.filter { FileTools.exists(tools.appendingPathComponent($0)) }, names)
        XCTAssertFalse(FileTools.exists(tools.appendingPathComponent("jdk")))
    }

    func testTheSweepPutsBackAToolSetAside() throws {
        let tools = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-tools-\(UUID().uuidString)"
        )
        defer { try? FileManager.default.removeItem(at: tools) }
        try FileManager.default.createDirectory(
            at: tools.appendingPathComponent("jdk.kmap-old"),
            withIntermediateDirectories: true
        )
        StagingSweep.run(in: tools, locks: try scratchFolder())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path), ["jdk"])
    }
}
