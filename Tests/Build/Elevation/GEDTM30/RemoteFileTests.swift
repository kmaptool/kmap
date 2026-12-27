#if !os(Windows)
import XCTest

@testable import kmap

final class RemoteFileTests: XCTestCase {
    func testARangeIsDownloadedOnceUntilForgotten() async throws {
        let asked = Counter()
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(Data(0..<200), to: request)
        }
        defer { server.stop() }
        let source = RemoteFile(server.url("/a")), file = reader(source)
        for _ in 0..<2 {
            let bytes = try await file.bytes(at: 10, count: 3)
            XCTAssertEqual(bytes, Data([10, 11, 12]))
        }
        XCTAssertEqual(asked.value, 1)
        _ = try await file.bytes(at: 10, count: 4)
        XCTAssertEqual(asked.value, 2)
        file.forget()
        _ = try await reader(source).bytes(at: 10, count: 3)
        XCTAssertEqual(asked.value, 3)
        _ = try await reader(source).bytes(at: 10, count: 3)
        XCTAssertEqual(asked.value, 3, "what one run read the next one has")
    }

    /// An index is small; a run of pixels is not.
    func testRangesAreKeptUpToAnAmount() async throws {
        let asked = Counter(), content = Data(count: 40 << 20)
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(content, to: request)
        }
        defer { server.stop() }
        let file = RemoteFile(server.url("/a"))
        for (count, requests) in [(1000, 1), (33 << 20, 2), (33 << 20, 3), (1000, 3)] {
            let bytes = try await reader(file).bytes(at: 0, count: count)
            XCTAssertEqual(bytes.count, count)
            XCTAssertEqual(asked.value, requests)
        }
    }

    /// The other ranges are requested as from a server that answers.
    func testAnAnswerIsOfTheWholeRun() async throws {
        let server = try LoopbackServer { .serving(Data(0..<200), to: $0) }
        defer { server.stop() }
        let file = RemoteFile(server.url("/a"))
        // The 2nd one reads what the 1st had, as a build after an estimate.
        for record in [ServerRecord(), ServerRecord()] {
            _ = try await reader(file, record).bytes(at: 10, count: 3)
            XCTAssertTrue(record.hasAnswered(server.url("/a")))
        }
    }

    /// Its ranges are at other places.
    func testNoRangeOfAnotherCopyIsRead() async throws {
        let size = Locked(200), modified = Locked("Tue, 06 Oct 2026 20:00:00 GMT")
        let server = try LoopbackServer { request in
            .serving(Data(count: size.withLock { $0 }), to: request, modified: modified.withLock { $0 })
        }
        defer { server.stop() }
        let file = RemoteFile(server.url("/a"))
        _ = try await reader(file).bytes(at: 10, count: 3)
        modified.withLock { $0 = "Tue, 06 Oct 2026 21:00:00 GMT" }
        _ = try await reader(file).bytes(at: 20, count: 3)
        size.withLock { $0 = 300 }
        do {
            _ = try await reader(file).bytes(at: 30, count: 3)
            XCTFail("a range of another copy")
        } catch DownloadError.changedMeanwhile {}
        file.forget()
        let bytes = try await reader(file).bytes(at: 30, count: 3)
        XCTAssertEqual(bytes.count, 3)
    }

    /// It may be of the copy before.
    func testARangeThatComesAfterItWasForgottenIsNotKept() async throws {
        let asked = Counter(), known = Locked<RemoteFile?>(nil)
        let server = try LoopbackServer { request in
            asked.increment()
            if asked.value == 1 { known.withLock { $0 }?.forget() }
            return .serving(Data(0..<200), to: request)
        }
        defer { server.stop() }
        let file = RemoteFile(server.url("/a")), before = reader(file)
        known.withLock { $0 = file }
        _ = try await before.bytes(at: 0, count: 10)
        _ = try await reader(file).bytes(at: 0, count: 10)
        XCTAssertEqual(asked.value, 2)
        _ = try await before.bytes(at: 0, count: 10)
        XCTAssertEqual(asked.value, 3, "a reader has 1 copy")
    }

    /// The answer is cut, and then the server is gone.
    func testARangeCutShortLeavesNoFile() async throws {
        let asked = Counter(), body = Data((0..<200).map { _ in UInt8.random(in: 0...255) })
        let server = try LoopbackServer { request in
            asked.increment()
            guard asked.value == 1 else { return .init(status: 404, headers: [("Content-Length", "0")]) }
            var reply = LoopbackServer.Reply.serving(body, to: request)
            reply.cut = 50
            return reply
        }
        defer { server.stop() }
        do {
            _ = try await reader(RemoteFile(server.url("/a"))).bytes(at: 0, count: 100)
            XCTFail("half a range")
        } catch {}
        XCTAssertGreaterThan(asked.value, 1)
        XCTAssertEqual(temporary(from: body.prefix(16)), [])
    }

    /// The only sign of an outage while the index is read.
    func testATryAgainIsInTheLogOfTheRun() async throws {
        let asked = Counter(), log = Log()
        let server = try LoopbackServer { request in
            asked.increment()
            return asked.value == 2 ? .init(status: 503) : .serving(Data(0..<200), to: request)
        }
        defer { server.stop() }
        let file = RemoteFileReader(file: RemoteFile(server.url("/a")), server: ServerRecord(), log: log)
        _ = try await file.bytes(at: 0, count: 10)
        XCTAssertEqual(log.snapshot().count, 0)
        _ = try await file.bytes(at: 10, count: 10)
        XCTAssertEqual(log.snapshot().map(\.severity), [.warn])
    }

    private func reader(_ file: RemoteFile, _ server: ServerRecord = ServerRecord()) -> RemoteFileReader {
        RemoteFileReader(file: file, server: server, log: Log())
    }

    /// Not those of a kmap beside.
    private func temporary(from start: Data) -> [String] {
        FileTools.contents(of: FileManager.default.temporaryDirectory)
            .filter { $0.lastPathComponent.hasPrefix("kmap-gedtm-") }
            .filter { (try? Data(contentsOf: $0))?.starts(with: start) == true }
            .map(\.lastPathComponent)
    }
}
#endif
