import XCTest

@testable import kmap

final class StagingSweepTests: XCTestCase {
    func testWhatAKilledInstallLeftGoesAndNothingElse() throws {
        let (tools, locks) = (try scratchFolder(), try scratchFolder())
        let names = [
            "jdk-unpack-1a2b3c4d", "unpack-1a2b3c4d", "mkgmap-patch-1a2b3c4d",
            "OpenJDK25U-jdk_x64_linux_hotspot_25_36.tar.gz", "mkgmap.new", "jdk", "mkgmap", "sea-latest.zip",
            "venv", "OpenJDK25U.tar.gz.part0", "OpenJDK25U.tar.gz.layout"
        ]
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
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: tools.path)),
            ["jdk", "mkgmap", "sea-latest.zip", "venv", "OpenJDK25U.tar.gz.part0", "OpenJDK25U.tar.gz.layout"]
        )
    }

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
        try Data("patched".utf8).write(to: mkgmap.appendingPathComponent("mkgmap-patched.jar.old"))
        try Data("new".utf8).write(to: mkgmap.appendingPathComponent("mkgmap-patched.jar"))
        let jdk = tools.appendingPathComponent("jdk.old", isDirectory: true)
        try FileManager.default.createDirectory(at: jdk, withIntermediateDirectories: true)
        try Data().write(to: jdk.appendingPathComponent("release"))

        ToolSwap.settleInterrupted(in: tools)

        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: tools.path)), ["jdk", "mkgmap"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: tools.appendingPathComponent("jdk/release").path))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: mkgmap.path), ["mkgmap-patched.jar"])
        XCTAssertEqual(try Data(contentsOf: mkgmap.appendingPathComponent("mkgmap-patched.jar")), Data("new".utf8))
    }

    func testTheSweepPutsBackAToolSetAside() throws {
        let tools = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(
            "kmap-tools-\(UUID().uuidString)"
        )
        defer { try? FileManager.default.removeItem(at: tools) }
        try FileManager.default.createDirectory(
            at: tools.appendingPathComponent("jdk.old"),
            withIntermediateDirectories: true
        )
        StagingSweep.run(in: tools, locks: try scratchFolder())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: tools.path), ["jdk"])
    }
}
