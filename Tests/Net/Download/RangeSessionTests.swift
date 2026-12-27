import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class RangeSessionTests: XCTestCase {
    func testARangeAnsweredFromElsewhereIsRefused() {
        XCTAssertTrue(RangeSession.serves("bytes 100-199/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("bytes 100-999/1000", asked: "bytes=100-"))
        XCTAssertFalse(RangeSession.serves("bytes 0-99/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("", asked: "bytes=100-199"), "unreadable is taken on trust")
        // Past the end would overfill the part.
        XCTAssertFalse(RangeSession.serves("bytes 100-999/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeSession.serves("bytes 100-199/*", asked: "bytes=100-199"))
    }

    func testTheWholeSizeARangeSpeaksOfIsRead() {
        XCTAssertEqual(RangeSession.wholeSize(in: "bytes 100-199/1200"), 1200)
        XCTAssertNil(RangeSession.wholeSize(in: "bytes 100-199/*"))
        XCTAssertNil(RangeSession.wholeSize(in: ""))
    }

    /// Before anyone waits for it, and also while the wait begins.
    func testATaskStoppedAtAnyMomentEnds() async throws {
        let folder = try scratchFolder()
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:9/x"))
        let ended = Counter()
        let run = Task {
            await withTaskGroup(of: Void.self) { group in
                for index in 0..<400 {
                    group.addTask {
                        let session = RangeSession(progress: DownloadProgress())
                        let part = RangeSessionPart(
                            index: 0,
                            start: 0,
                            end: 9,
                            url: folder.appendingPathComponent("\(index)")
                        )
                        let fetch = Task { try await session.fetch(part, from: url, ranged: true) }
                        if index % 2 == 0 { await Task.yield() }
                        fetch.cancel()
                        if case .failure = await fetch.result { ended.increment() }
                    }
                }
            }
        }
        _ = try await settled(run, "the stopped fetches")
        XCTAssertEqual(ended.value, 400)
    }

    func testCancellingIsRememberedAndRefusesFurtherWork() async throws {
        // The pause before a retry may end after the cancel.
        let session = RangeSession(progress: DownloadProgress())
        XCTAssertFalse(session.isCancelled)
        session.cancel()
        XCTAssertTrue(session.isCancelled)
        let part = RangeSessionPart(
            index: 0,
            start: 0,
            end: 9,
            url: try scratchFolder().appendingPathComponent("x.part0")
        )
        do {
            try await session.fetch(part, from: URL(string: "https://example.invalid/x")!, ranged: true)
            XCTFail("fetched on a cancelled session")
        } catch DownloadError.cancelled {
        } catch {
            XCTFail("\(error)")
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: part.url.path), "nothing was opened")
    }

    /// The end is kept until it is read.
    func testTheEndOfATaskIsToldLater() async throws {
        let receiver = RangeSession.receiver
        let file = try scratchFolder().appendingPathComponent("part")
        let task = RangeSession.connections.dataTask(with: try XCTUnwrap(URL(string: "http://127.0.0.1:9/x")))
        let part = RangeSessionPart(index: 0, start: 0, end: 9, url: file)
        receiver.expect(task, of: part, DownloadProgress(), into: try FileTools.openForWriting(file), room: part.length)
        task.cancel()
        try await Task.sleep(nanoseconds: 200_000_000)
        let run = Task { try await receiver.end(of: task) { XCTFail("it has ended") } }
        let result = try await settled(run, "the wait")
        XCTAssertThrowsError(try result.get())
    }
}
