import XCTest

@testable import kmap

final class FolderLockTests: XCTestCase {
    /// Not on the volume of the work folder, where locking may not work.
    func testTheBuildLockGoesWithTheWorkFolder() throws {
        let work = try scratchFolder()
        let build = PipelineFixture.context(workRoot: work)
        XCTAssertEqual(
            FolderLock.url(FolderLock.workPrefix, for: build.recipe.workDirectory).deletingLastPathComponent(),
            Paths.locks
        )
        Folders.ensure(Paths.locks)
        let held = try XCTUnwrap(
            HeldLock(trying: FolderLock.url(FolderLock.workPrefix, for: build.recipe.workDirectory))
        )
        XCTAssertNil(
            HeldLock(
                trying: FolderLock.url(
                    FolderLock.workPrefix,
                    for: PipelineFixture.context(workRoot: work).recipe.workDirectory
                )
            ),
            "another build of the region waits"
        )
        XCTAssertNotNil(
            HeldLock(
                trying: FolderLock.url(
                    FolderLock.workPrefix,
                    for: PipelineFixture.context(workRoot: try scratchFolder()).recipe.workDirectory
                )
            ),
            "one elsewhere does not"
        )
        withExtendedLifetime(held) {}
    }

    func testBuildsLandingInOneFolderShareItsLock() throws {
        let one = PipelineFixture.context(workRoot: try scratchFolder()),
            other = PipelineFixture.context(workRoot: try scratchFolder())
        XCTAssertNotEqual(
            FolderLock.url(FolderLock.workPrefix, for: one.recipe.workDirectory),
            FolderLock.url(FolderLock.workPrefix, for: other.recipe.workDirectory)
        )
        XCTAssertEqual(
            FolderLock.url(FolderLock.outputPrefix, for: one.recipe.outputFolder.url),
            FolderLock.url(FolderLock.outputPrefix, for: other.recipe.outputFolder.url)
        )
        XCTAssertEqual(
            FolderLock.url(FolderLock.outputPrefix, for: one.recipe.outputFolder.url).deletingLastPathComponent(),
            Paths.locks,
            "not in the folder of maps"
        )
    }

    /// As if 3 days later: Windows does not change the time of a held lock.
    func testOldFolderLocksAreSweptButNotOneHeld() throws {
        let locks = try scratchFolder()
        let later = Date().addingTimeInterval(3 * 86_400)
        let busy = locks.appendingPathComponent("output-b.lock")
        let held = try XCTUnwrap(HeldLock(trying: busy))
        XCTAssertGreaterThan(
            try XCTUnwrap(FileTools.modified(of: busy)),
            Date().addingTimeInterval(-60),
            "a take says when it was taken"
        )
        for name in ["output-a.lock", "work-a.lock", "download-x.lock", "tools-in-use.lock", "output-fresh.lock"] {
            try Data().write(to: locks.appendingPathComponent(name))
        }
        try FileDates.setModified(
            locks.appendingPathComponent("output-fresh.lock"),
            to: later.addingTimeInterval(-3600)
        )
        FolderLock.removeOld(in: locks, now: later)
        withExtendedLifetime(held) {}
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: locks.path)),
            ["output-b.lock", "tools-in-use.lock", "output-fresh.lock"]
        )
    }

    /// As for 2 kmaps that change 1 file: with 2 locks an edit would be lost.
    func testAFileHasOneLockWhileItIsReplaced() throws {
        let file = try scratchFolder().appendingPathComponent("rules.txt")
        try FileTools.write("0", to: file)
        let name = FolderLock.url("rules-", for: file), others = Locked<Set<URL>>([]), isDone = Locked(false)
        DispatchQueue.concurrentPerform(iterations: 4) { worker in
            if worker == 0 {
                for number in 0..<300 { try? FileTools.write("\(number)", to: file) }
                isDone.withLock { $0 = true }
                return
            }
            while !isDone.withLock({ $0 }) {
                let now = FolderLock.url("rules-", for: file)
                if now != name { others.withLock { _ = $0.insert(now) } }
            }
        }
        XCTAssertEqual(others.withLock { $0 }, [])
    }
}
