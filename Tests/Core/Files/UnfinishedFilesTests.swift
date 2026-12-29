import XCTest

@testable import kmap

final class UnfinishedFilesTests: XCTestCase {
    private func file(_ name: String) throws -> URL {
        let url = try scratchFolder().appendingPathComponent(name)
        try FileTools.write("half", to: url)
        return url
    }

    func testOnlyWhatIsUnfinishedIsRemoved() throws {
        let files = UnfinishedFiles()
        let (half, whole) = (try file("half"), try file("whole"))
        files.add(half)
        files.add(whole)
        files.forget(whole)
        files.removeAll()
        XCTAssertFalse(FileTools.exists(half))
        XCTAssertTrue(FileTools.exists(whole))
    }

    /// Another thread may start a file meanwhile.
    func testAFileStartedWhileTheProgramEndsIsRemovedToo() throws {
        let files = UnfinishedFiles()
        files.removeAll()
        let late = try file("late")
        files.add(late)
        XCTAssertFalse(FileTools.exists(late))
    }

    func testNothingIsToBeWrittenOnceTheProgramEnds() throws {
        let files = UnfinishedFiles()
        let file = try file("x")
        XCTAssertTrue(files.add(file))
        files.removeAll()
        XCTAssertFalse(files.add(file))
        XCTAssertFalse(files.forget(file))
    }

    func testAFolderBeingCopiedIsGoneForGood() async throws {
        let place = try scratchFolder()
        let source = place.appendingPathComponent("source")
        Folders.ensure(source)
        for at in 0..<400 { try FileTools.write(Data(count: 20_000), to: source.appendingPathComponent("\(at)")) }
        for round in 0..<20 {
            let files = UnfinishedFiles()
            let copy = place.appendingPathComponent("copy\(round)")
            files.add(copy)
            let copying = Task.detached { try? FileTools.copy(source, to: copy) }
            let deadline = Date().addingTimeInterval(10)
            while !FileTools.exists(copy), Date() < deadline { try await Task.sleep(nanoseconds: 200_000) }
            files.removeAll()
            _ = await copying.value
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: place.path), ["source"])
    }

    /// Windows removes no open file. The wait is 1 for all of them.
    func testManyOpenFilesDoNotHoldUpTheEnd() throws {
        let files = UnfinishedFiles()
        let handles = try (0..<12).map { at in
            let file = try file("open\(at)")
            files.add(file)
            return try FileTools.openForWriting(file, appending: false)
        }
        let started = Date()
        files.removeAll()
        XCTAssertLessThan(Date().timeIntervalSince(started), 6)
        for handle in handles { try handle.close() }
    }
}
