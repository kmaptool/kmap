import XCTest

@testable import kmap

final class SharedStylesTests: XCTestCase {
    private var root = URL(fileURLWithPath: "/tmp")
    private var shared: SharedStyles { SharedStyles(directory: root) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-styles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func rules(_ name: String, lines: String = "a=b") throws -> URL {
        let folder = root.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in RuleFiles.drawing { try FileTools.write(lines, to: folder.appendingPathComponent(file)) }
        return folder
    }

    func testAnInstalledRuleSetIsKnownByItsMarker() throws {
        let folder = root.appendingPathComponent("recovered-x", isDirectory: true)
        XCTAssertFalse(shared.holds(folder, marker: "1"))
        try shared.install(rules(".x-build-1", lines: "first"), as: folder, marker: "1")
        XCTAssertTrue(shared.holds(folder, marker: "1"))
        XCTAssertFalse(shared.holds(folder, marker: "2"))
        try shared.install(rules(".x-build-2", lines: "second"), as: folder, marker: "2")
        XCTAssertTrue(shared.holds(folder, marker: "2"))
        XCTAssertEqual(try String(contentsOf: folder.appendingPathComponent("lines"), encoding: .utf8), "second")
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(atPath: root.path).filter { $0 != ".lock" },
            ["recovered-x"]
        )
        for file in RuleFiles.drawing {
            let url = folder.appendingPathComponent(file)
            FileTools.removeIfPresent(url)
            XCTAssertFalse(shared.holds(folder, marker: "2"), "a marker without \(file)")
            try FileTools.write("a=b", to: url)
            XCTAssertTrue(shared.holds(folder, marker: "2"))
        }
    }

    func testAPersonsFolderOfThatNameIsNotReplaced() throws {
        let theirs = try rules("recovered-x", lines: "theirs")
        XCTAssertThrowsError(try shared.install(rules(".x-build-1"), as: theirs, marker: "1")) {
            guard case StyleError.usersOwnFolder = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(try String(contentsOf: theirs.appendingPathComponent("lines"), encoding: .utf8), "theirs")
    }

    /// A build would write through a link into the user's files.
    func testASnapshotIsARealCopyOfWhatWasPrepared() throws {
        let real = root.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileTools.write("highway=path [0x16 resolution 23]", to: real.appendingPathComponent("lines"))
        try FileTools.write("mine", to: real.appendingPathComponent("kmap-version"))
        let link = root.appendingPathComponent("linked")
        do {
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        } catch {
            // Windows gives links only to some users.
            throw XCTSkip("no symbolic links here: \(error)")
        }

        let copy = root.appendingPathComponent("copy")
        XCTAssertTrue(try shared.snapshot(link, to: copy, expecting: "mine"))
        XCTAssertEqual(FileTools.type(of: copy), FileAttributeType.typeDirectory)
        try FileTools.write("changed", to: copy.appendingPathComponent("lines"))
        XCTAssertEqual(
            try String(contentsOf: real.appendingPathComponent("lines"), encoding: .utf8),
            "highway=path [0x16 resolution 23]"
        )

        XCTAssertFalse(try shared.snapshot(real, to: copy, expecting: "another build's"))
    }

    func testASnapshotCutShortLeavesNoCopyBehind() throws {
        #if os(Windows)
        throw XCTSkip("permissions do not stop a read here")
        #else
        try XCTSkipIf(getuid() == 0, "root reads whatever the permissions say")
        let real = root.appendingPathComponent("real")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileTools.write("highway=path [0x16 resolution 23]", to: real.appendingPathComponent("lines"))
        let unreadable = real.appendingPathComponent("points")
        try FileTools.write("amenity=cafe [0x2a0e resolution 24]", to: unreadable)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: unreadable.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: unreadable.path) }

        let copy = root.appendingPathComponent("copy")
        XCTAssertThrowsError(try shared.snapshot(real, to: copy))
        XCTAssertFalse(FileTools.exists(copy), "the build falls back to the shared rules, not to half of them")
        #endif
    }

    func testAbandonedStyleBuildsAreSweptAfterADay() throws {
        for name in [
            ".neutral-build-1A2B3C4D", ".base-build-1A2B3C4D", "unpack-1A2B3C4D", ".unpack-5E6F7A8B", "unpack-maps",
            "kmap-base", "mine", ".lock", ".kmap-base.old", ".recovered-topo.old", "recovered-mine.old", "mine.old"
        ] {
            try FileManager.default.createDirectory(
                at: root.appendingPathComponent(name),
                withIntermediateDirectories: true
            )
        }
        shared.removeAbandoned()
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: root.path)),
            [
                ".neutral-build-1A2B3C4D", ".base-build-1A2B3C4D", "unpack-1A2B3C4D", ".unpack-5E6F7A8B",
                "unpack-maps", "kmap-base", "mine", ".lock", "recovered-topo", "recovered-mine.old", "mine.old"
            ]
        )
        shared.removeAbandoned(now: Date().addingTimeInterval(2 * 86_400))
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: root.path)),
            ["unpack-maps", "kmap-base", "mine", ".lock", "recovered-topo", "recovered-mine.old", "mine.old"],
            "the user's own folders stay"
        )
    }

    func testRulesWithAFileMissingAreNotInstalled() throws {
        let folder = root.appendingPathComponent("kmap-base"), build = try rules(".base-build-1")
        FileTools.removeIfPresent(build.appendingPathComponent("points"))
        XCTAssertThrowsError(try shared.install(build, as: folder, marker: "1")) {
            guard case StyleError.incomplete(missing: ["points"]) = $0 else { return XCTFail("\($0)") }
        }
        XCTAssertFalse(FileTools.exists(folder))
    }

    func testOnlyOneAtATimeHoldsTheStyles() {
        let shared = shared, inside = Locked(0), most = Locked(0)
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            shared.locked {
                let now = inside.withLock { count -> Int in
                    count += 1
                    return count
                }
                most.withLock { $0 = max($0, now) }
                Thread.sleep(forTimeInterval: 0.002)
                inside.withLock { $0 -= 1 }
            }
        }
        XCTAssertEqual(most.withLock { $0 }, 1)
    }
}
