#if !os(Windows)
import XCTest

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@testable import kmap

/// The downloader against a local server with the faults of real ones.
final class DownloaderServerTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("dl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func body(_ count: Int, version: Int = 0) -> Data {
        Data((0..<count).map { UInt8(($0 * 7 + version * 13) & 0xFF) })
    }

    /// The bytes of a `Range` header, within the file.
    private static func range(_ header: String?, size: Int) -> ClosedRange<Int>? {
        guard let spec = header?.split(separator: "=").last else { return nil }
        let ends = spec.split(separator: "-", omittingEmptySubsequences: false)
        guard let from = Int(ends[0]) else { return nil }
        let to = ends.count > 1 ? Int(ends[1]) ?? size - 1 : size - 1
        return from...min(to, size - 1)
    }

    private func fetch(
        _ server: LoopbackServer,
        _ path: String,
        connections: Int,
        with downloader: Downloader = Downloader(log: Log())
    ) async throws -> Data {
        let destination = directory.appendingPathComponent("file")
        try await downloader.download(url: server.url(path), to: destination, connections: connections)
        return try Data(contentsOf: destination)
    }

    /// A proxy that gives at most 64 KB of a range: each answer is short and without an error.
    func testAServerCappingRangesStillDeliversTheWholeFile() async throws {
        let size = 1_000_000
        let file = Self.body(size)
        let server = try LoopbackServer { request in
            guard let range = Self.range(request.header("Range"), size: size) else {
                return .init(
                    status: 200,
                    headers: [("Content-Length", "\(size)"), ("Accept-Ranges", "bytes")],
                    body: file
                )
            }
            let end = min(range.upperBound, range.lowerBound + 65_535)
            return .init(
                status: 206,
                headers: [
                    ("Content-Length", "\(end - range.lowerBound + 1)"),
                    ("Content-Range", "bytes \(range.lowerBound)-\(end)/\(size)"), ("Accept-Ranges", "bytes")
                ],
                body: file.subdata(in: range.lowerBound..<(end + 1))
            )
        }
        defer { server.stop() }
        let got = try await fetch(server, "/capped", connections: 2)
        XCTAssertEqual(got, file)
    }

    /// Replaced after the first half: the download starts over, and the 2 copies are not joined.
    func testAFileReplacedMidwayIsFetchedAgainNotSpliced() async throws {
        let size = 400_000
        let gets = Locked(0)
        let server = try LoopbackServer { request in
            let version = gets.withLock { $0 } == 0 ? 0 : 1
            let modified = "Mon, 0\(version + 1) Jan 2024 00:00:00 GMT"
            let file = Self.body(size, version: version)
            var headers = [("Accept-Ranges", "bytes"), ("Last-Modified", modified)]
            guard request.method == "GET" else {
                return .init(status: 200, headers: headers + [("Content-Length", "\(size)")])
            }
            let first = gets.withLock { count in
                count += 1
                return count == 1
            }
            guard let range = Self.range(request.header("Range"), size: size),
                request.header("If-Range").map({ $0 == modified }) ?? true
            else {
                return .init(status: 200, headers: headers + [("Content-Length", "\(size)")], body: file)
            }
            headers += [
                ("Content-Length", "\(range.count)"),
                ("Content-Range", "bytes \(range.lowerBound)-\(range.upperBound)/\(size)")
            ]
            let slice = file.subdata(in: range.lowerBound..<(range.upperBound + 1))
            return .init(status: 206, headers: headers, body: slice, cut: first ? slice.count / 2 : nil)
        }
        defer { server.stop() }
        let got = try await fetch(server, "/replaced", connections: 1)
        XCTAssertEqual(got, Self.body(size, version: 1))
    }

    /// The server ignores `If-Range`: only the date of the answer differs.
    func testARangeOfAnotherCopyIsNotJoined() async throws {
        let size = 100_000, dates = [1, 2].map { "Mon, 0\($0) Jan 2024 00:00:00 GMT" }
        let files = PartFiles(destination: directory.appendingPathComponent("file")), ranges = Locked<[String?]>([])
        try files.keepLayout(size: Int64(size), count: 1, lastModified: dates[0])
        try FileTools.write(Self.body(size).prefix(size / 2), to: files.part(0))
        let server = try LoopbackServer { request in
            // Replaced after it was sized.
            let version = ranges.withLock { ranges in
                if request.method == "GET" { ranges.append(request.header("Range")) }
                return min(ranges.count, 1)
            }
            return .serving(Self.body(size, version: version), to: request, modified: dates[version])
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, Self.body(size, version: 1))
        XCTAssertEqual(ranges.withLock { $0.first }, "bytes=\(size / 2)-\(size - 1)", "it went on from the part")
    }

    /// It has no such bytes.
    func testAFileReplacedByAShorterOneIsFetchedAgain() async throws {
        let gets = Counter(), short = Self.body(20_000, version: 1)
        let server = try LoopbackServer { request in
            guard gets.value > 0 else {
                var reply = LoopbackReply.serving(Self.body(100_000), to: request)
                if request.method == "GET" {
                    reply.cut = 50_000
                    gets.increment()
                }
                return reply
            }
            if let range = request.header("Range")?.dropFirst("bytes=".count).prefix(while: \.isNumber),
                Int(range) ?? 0 >= short.count
            {
                return .init(status: 416, headers: [("Content-Length", "0")])
            }
            return .serving(short, to: request)
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, short)
    }

    /// 1 proxy of several, or the page of a network, in the middle of a download.
    func testAnAnswerThatIsNoRangeIsAskedForAgain() async throws {
        let file = Self.body(50_000), page = Data("<html>wait</html>".utf8)
        for status in [200, 202, 203] {
            let gets = Counter(), whole = Counter()
            let server = try LoopbackServer { request in
                var reply = LoopbackReply.serving(file, to: request)
                guard request.method == "GET" else { return reply }
                if request.header("Range") == nil { whole.increment() }
                gets.increment()
                if gets.value == 1 { reply.cut = 20_000 }
                guard gets.value == 2 else { return reply }
                return .init(status: status, headers: [("Content-Length", "\(page.count)")], body: page)
            }
            defer { server.stop() }
            let got = try await fetch(server, "/x", connections: 1)
            XCTAssertEqual(got, file, "\(status)")
            XCTAssertEqual(whole.value, 0, "\(status)")
        }
    }

    /// As the signed addresses of a store.
    func testAnAddressThatExpiresIsAskedForAnew() async throws {
        let file = Self.body(50_000), signed = Counter()
        let server = try LoopbackServer { request in
            if request.path == "/x" {
                if request.method == "GET" { signed.increment() }
                return .init(status: 302, headers: [("Location", "/\(signed.value)"), ("Content-Length", "0")])
            }
            guard request.path == "/\(signed.value)" else {
                return .init(status: 403, headers: [("Content-Length", "0")])
            }
            var reply = LoopbackReply.serving(file, to: request)
            if request.method == "GET", signed.value == 0 {
                reply.cut = 20_000
                signed.increment()
            }
            return reply
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// By then the name of the newest file leads to the next one.
    func testARetryStaysWithTheCopyThatWasBegun() async throws {
        let old = Self.body(50_000), isMoved = Locked(false), others = Counter()
        let server = try LoopbackServer { request in
            if request.path == "/x" {
                let next = isMoved.withLock { $0 } ? "/new" : "/old"
                return .init(status: 302, headers: [("Location", next), ("Content-Length", "0")])
            }
            guard request.path == "/old" else {
                others.increment()
                return .serving(Self.body(50_000, version: 1), to: request, modified: "Wed, 07 Oct 2026 20:00:00 GMT")
            }
            var reply = LoopbackReply.serving(old, to: request)
            if request.method == "GET", !isMoved.withLock({ $0 }) {
                reply.cut = 20_000
                isMoved.withLock { $0 = true }
            }
            return reply
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, old)
        XCTAssertEqual(others.value, 0)
    }

    /// The host that gave the size is gone by the first range.
    func testAnAddressThatCannotBeReachedIsLeft() async throws {
        let file = Self.body(5000), gone = Locked<LoopbackServer?>(nil), isGone = Locked(false)
        let mirror = try LoopbackServer { request in
            isGone.withLock { $0 = true }
            gone.withLock { $0 }?.stop()
            return .serving(file, to: request)
        }
        gone.withLock { $0 = mirror }
        addTeardownBlock { mirror.stop() }
        let away = mirror.url("/x").absoluteString
        let server = try LoopbackServer { request in
            guard !isGone.withLock({ $0 }) else { return .serving(file, to: request) }
            return .init(status: 302, headers: [("Location", away), ("Content-Length", "0")])
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// It takes the connection and drops it, each time.
    func testAnAddressThatBringsNothingIsLeft() async throws {
        let file = Self.body(5000), drops = Counter()
        let server = try LoopbackServer { request in
            if request.path == "/away" {
                guard request.method == "GET" else { return .serving(file, to: request) }
                drops.increment()
                return .init(status: 0, isDropped: true)
            }
            guard drops.value == 0 else { return .serving(file, to: request) }
            return .init(status: 302, headers: [("Location", "/away"), ("Content-Length", "0")])
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// As an address signed for 1 method.
    func testAnAddressThatOnlyTellsTheSizeIsLeft() async throws {
        let file = Self.body(5000)
        let server = try LoopbackServer { request in
            if request.path == "/x" {
                let next = "/" + request.method
                return .init(status: 302, headers: [("Location", next), ("Content-Length", "0")])
            }
            return request.path == "/" + request.method
                ? .serving(file, to: request) : .init(status: 403, headers: [("Content-Length", "0")])
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(got, file)
    }

    /// The bytes would be written at the wrong place.
    func testBytesOfAnotherRangeAreNotTaken() async throws {
        let file = Self.body(50_000), gets = Counter()
        let server = try LoopbackServer { request in
            guard request.method == "GET" else { return .serving(file, to: request) }
            gets.increment()
            guard gets.value <= 2 else { return .serving(file, to: request) }
            return .init(
                status: 206,
                headers: [("Content-Length", "20000"), ("Content-Range", "bytes 0-19999/50000")],
                body: file.prefix(20_000)
            )
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// The server sends no date: only the size differs. The new copy too is fetched by ranges.
    func testARangeOfAFileOfAnotherSizeIsNotJoined() async throws {
        let isReplaced = Locked(false), whole = Counter(), later = Self.body(60_000, version: 1)
        let server = try LoopbackServer { request in
            let file = isReplaced.withLock { $0 } ? later : Self.body(50_000)
            var reply = LoopbackReply.serving(file, to: request)
            reply.headers.removeAll { $0.0 == "Last-Modified" }
            if request.method == "HEAD" {
                isReplaced.withLock { $0 = true }
            } else if request.header("Range") == nil {
                whole.increment()
            }
            return reply
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, later)
        XCTAssertEqual(whole.value, 0)
    }

    /// 3 empty answers in a row are the end of it, not 3 in all.
    func testEmptyAnswersBetweenBytesAreNoEnd() async throws {
        let file = Self.body(4000), gets = Counter()
        let server = try LoopbackServer { request in
            guard request.method == "GET", let range = Self.range(request.header("Range"), size: 4000) else {
                return .serving(file, to: request)
            }
            gets.increment()
            guard gets.value % 2 == 0 else { return .init(status: 206, headers: [("Content-Length", "0")]) }
            let end = min(range.lowerBound + 999, 3999)
            return .init(
                status: 206,
                headers: [
                    ("Content-Length", "\(end - range.lowerBound + 1)"),
                    ("Content-Range", "bytes \(range.lowerBound)-\(end)/4000")
                ],
                body: file.subdata(in: range.lowerBound..<end + 1)
            )
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// Otherwise the range would be of 2 copies.
    func testBytesOfTheCopyBeforeAreNotKept() async throws {
        let server = try LoopbackServer { .serving(Self.body(300), to: $0) }
        addTeardownBlock { server.stop() }
        let file = directory.appendingPathComponent("range"), part = PartFiles(destination: file).part(0)
        try FileTools.write(Data(count: 40), to: part)
        do {
            try await Downloader(log: Log())
                .download(url: server.url("/x"), from: 0, count: 100, of: RemoteCopy(size: 200), to: file)
            XCTFail("a range of another copy")
        } catch DownloadError.changedMeanwhile {}
        XCTAssertFalse(FileTools.exists(part) || FileTools.exists(file))
    }

    /// Then another copy comes whole, and not as a range.
    func testARangeIsAskedOfTheCopyThatWasSized() async throws {
        let asked = Locked<String?>(nil)
        let server = try LoopbackServer { request in
            asked.withLock { $0 = request.header("If-Range") }
            return .serving(Self.body(100), to: request)
        }
        addTeardownBlock { server.stop() }
        var part = RangeSessionPart(index: 0, start: 0, end: 99, url: directory.appendingPathComponent("part"))
        part.lastModified = LoopbackReply.modified
        try await RangeSession(progress: DownloadProgress()).fetch(part, from: server.url("/x"), ranged: true)
        XCTAssertEqual(asked.withLock { $0 }, LoopbackReply.modified)
    }

    /// Also between the creation of a request and its start. Each holds a thread of the server.
    func testASessionStoppedAtAnyMomentEnds() async throws {
        let mayAnswer = Locked(false)
        let server = try LoopbackServer { _ in
            while !mayAnswer.withLock({ $0 }) { usleep(10_000) }
            return .init(status: 404)
        }
        addTeardownBlock {
            mayAnswer.withLock { $0 = true }
            server.stop()
        }
        let folder = directory!, ended = Counter()
        let run = Task {
            for round in 0..<48 {
                let session = RangeSession(progress: DownloadProgress())
                let part = RangeSessionPart(index: 0, start: 0, end: 9, url: folder.appendingPathComponent("\(round)"))
                let fetch = Task { try await session.fetch(part, from: server.url("/x"), ranged: true) }
                usleep(UInt32(round) * 5)
                session.cancel()
                _ = await fetch.result
                ended.increment()
            }
        }
        _ = try await settled(run, "the stopped sessions").get()
        XCTAssertEqual(ended.value, 48)
    }

    /// The connection breaks after the last byte.
    func testAPartWithAllItsBytesIsDoneWhateverTheError() async throws {
        let file = Self.body(5000), isAskedPastTheEnd = Locked(false)
        let server = try LoopbackServer { request in
            var reply = LoopbackReply.serving(file, to: request)
            guard request.method == "GET" else { return reply }
            if request.header("Range")?.hasPrefix("bytes=5000-") == true { isAskedPastTheEnd.withLock { $0 = true } }
            reply.headers[0] = ("Content-Length", "5001")
            return reply
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
        XCTAssertFalse(isAskedPastTheEnd.withLock { $0 })
    }

    /// On Linux an answer to the redirect of a stopped task crashed the process.
    func testARedirectedRangeMayBeStoppedAtAnyMoment() async throws {
        let server = try LoopbackServer { request in
            guard request.path == "/x" else { return .serving(Self.body(1000), to: request) }
            return .init(status: 302, headers: [("Location", "/y"), ("Content-Length", "0")])
        }
        addTeardownBlock { server.stop() }
        let ended = Counter(), folder = directory!
        let run = Task {
            for round in 0..<1000 {
                let file = folder.appendingPathComponent("\(round)")
                let fetch = Task {
                    try await Downloader(log: Log())
                        .download(url: server.url("/x"), from: 0, count: 1000, to: file, locking: false)
                }
                try await Task.sleep(nanoseconds: UInt64(round % 32) * 50_000)
                fetch.cancel()
                _ = await fetch.result
                ended.increment()
            }
        }
        _ = try await settled(run, "the stopped ranges").get()
        XCTAssertEqual(ended.value, 1000)
    }

    /// The connection drops once, and the file comes again from the start.
    func testAServerWithoutRangesIsAskedAgainFromTheTop() async throws {
        let size = 300_000
        let file = Self.body(size)
        let gets = Locked(0)
        let server = try LoopbackServer { request in
            let headers = [("Content-Length", "\(size)"), ("Accept-Ranges", "none")]
            guard request.method == "GET" else { return .init(status: 200, headers: headers) }
            let first = gets.withLock { count in
                count += 1
                return count == 1
            }
            return .init(status: 200, headers: headers, body: file, cut: first ? size / 3 : nil)
        }
        defer { server.stop() }
        let downloader = Downloader(log: Log())
        let got = try await fetch(server, "/plain", connections: 2, with: downloader)
        XCTAssertEqual(got, file)
        // The bytes of the dropped try are not counted twice.
        XCTAssertEqual(downloader.progress.fraction, 1, accuracy: 0.001)
    }

    /// Each try brings bytes that the next cannot use. macOS may lose those of a dropped
    /// connection, and such a try is not counted.
    func testAFileThatNeverComesWholeWithoutRangesIsGivenUp() async throws {
        let gets = Counter()
        let server = try LoopbackServer { request in
            let headers = [("Content-Length", "30000"), ("Accept-Ranges", "none")]
            guard request.method == "GET" else { return .init(status: 200, headers: headers) }
            gets.increment()
            return .init(status: 200, headers: headers, body: Self.body(30_000), cut: gets.value > 100 ? nil : 10_000)
        }
        defer { server.stop() }
        do {
            _ = try await fetch(server, "/plain", connections: 1, with: Downloader(log: Log()) { _ in })
            XCTFail("the file never came whole")
        } catch { XCTAssertTrue(error is URLError, "\(error)") }
        XCTAssertGreaterThan(gets.value, RetryPatience.tries)
    }

    /// A file with fewer bytes than connections has no empty parts.
    func testAOneByteFileOverSeveralConnections() async throws {
        let file = Self.body(1)
        let server = try LoopbackServer { request in
            let headers = [("Content-Length", "1"), ("Accept-Ranges", "bytes")]
            if request.header("Range") != nil {
                return .init(status: 206, headers: headers + [("Content-Range", "bytes 0-0/1")], body: file)
            }
            return .init(status: 200, headers: headers, body: file)
        }
        defer { server.stop() }
        let got = try await fetch(server, "/tiny", connections: 4)
        XCTAssertEqual(got, file)
    }

    /// HEAD is of the file, and GET returns the page of a network that needs a login.
    func testAPageInPlaceOfAFileIsNoPartOfIt() async throws {
        let file = Self.body(50_000), page = Data("<html>login</html>".utf8), isOpen = Locked(false)
        let server = try LoopbackServer { request in
            guard request.method != "HEAD", !isOpen.withLock({ $0 }) else { return .serving(file, to: request) }
            return .init(status: 200, headers: [("Content-Length", "\(page.count)")], body: page)
        }
        addTeardownBlock { server.stop() }
        do {
            _ = try await fetch(server, "/x", connections: 1)
            XCTFail("the page is taken for the file")
        } catch {
            guard case DownloadError.wrongLength = error else { return XCTFail("\(error)") }
        }
        isOpen.withLock { $0 = true }
        let got = try await fetch(server, "/x", connections: 1)
        XCTAssertEqual(got, file)
    }

    /// The answer may be cached, as it has a date.
    func testTheSizeIsAskedOfTheServerEachTime() async throws {
        let file = Self.body(50_000), page = Data("<html>login</html>".utf8), isOpen = Locked(false)
        let server = try LoopbackServer { .serving(isOpen.withLock { $0 } ? file : page, to: $0) }
        addTeardownBlock { server.stop() }
        let first = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(first, page)
        isOpen.withLock { $0 = true }
        let size = try await RemoteProbe.info(of: server.url("/x")).size
        XCTAssertEqual(size, 50_000)
    }

    /// Each answer is without an error, and none brings another byte.
    func testARangeThatStaysShortIsNoFile() async throws {
        let server = try LoopbackServer { request in
            guard request.header("Range") == "bytes=0-99" else {
                return .init(status: 206, headers: [("Content-Length", "0")])
            }
            return .init(status: 206, headers: [("Content-Length", "40")], body: Self.body(40))
        }
        addTeardownBlock { server.stop() }
        let destination = directory.appendingPathComponent("chunk")
        do {
            try await Downloader(log: Log())
                .download(url: server.url("/x"), from: 0, count: 100, to: destination, locking: false)
            XCTFail("40 bytes of 100")
        } catch {
            guard case DownloadError.wrongLength(100, 40) = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(destination))
    }

    /// A full disk is recognised by the error.
    func testAFailedWriteIsToldAsItIs() async throws {
        let server = try LoopbackServer { .serving(Self.body(1000), to: $0) }
        addTeardownBlock { server.stop() }
        let file = directory.appendingPathComponent("part")
        try FileTools.write("", to: file)
        let receiver = RangeSession.receiver, task = RangeSession.connections.dataTask(with: server.url("/x"))
        let part = RangeSessionPart(index: 0, start: 0, end: 999, url: file)
        // Not open for writing.
        receiver.expect(
            task,
            of: part,
            DownloadProgress(),
            into: try FileHandle(forReadingFrom: file),
            room: part.length
        )
        do {
            try await receiver.end(of: task) { task.resume() }
            XCTFail("nothing is written")
        } catch {
            XCTAssertFalse(error is DownloadError, "\(error)")
            XCTAssertNotEqual((error as NSError).domain, NSURLErrorDomain, "\(error)")
        }
    }

    /// Its body may be a whole file of gigabytes.
    func testTheBodyOfARefusedAnswerIsNotReceived() async throws {
        let body = Data(count: 64 << 20)
        let server = try LoopbackServer { _ in .init(status: 200, body: body, pause: 0.001) }
        addTeardownBlock { server.stop() }
        let part = RangeSessionPart(index: 0, start: 0, end: 99, url: directory.appendingPathComponent("part"))
        do {
            try await RangeSession(progress: DownloadProgress()).fetch(part, from: server.url("/x"), ranged: true)
            XCTFail("it is of the whole file")
        } catch {
            guard case DownloadError.rangesIgnored = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(part.written, 0)
        XCTAssertLessThan(server.sent.withLock { $0 }, body.count / 2)
    }

    /// As many as the tiles of a large map. On Linux a separate session for each kept 4 files open.
    func testDownloadsLeaveNoFilesOpen() async throws {
        let server = try LoopbackServer { .serving(Self.body(1000), to: $0) }
        addTeardownBlock { server.stop() }
        _ = try await fetch(server, "/x", connections: 1)
        func open() -> Int { FolderListing.contents(of: URL(fileURLWithPath: "/dev/fd")).count }
        let before = open()
        for _ in 0..<100 { _ = try await fetch(server, "/x", connections: 1) }
        XCTAssertLessThan(open() - before, 100)
    }

    func testCancellingADownloadLeavesTheOthersAlone() async throws {
        let isAsked = Locked(false), mayAnswer = Locked(false)
        let server = try LoopbackServer { request in
            if request.method == "GET" {
                isAsked.withLock { $0 = true }
                while !mayAnswer.withLock({ $0 }) { usleep(10_000) }
            }
            return .serving(Self.body(1000), to: request)
        }
        addTeardownBlock {
            mayAnswer.withLock { $0 = true }
            server.stop()
        }
        let stopped = Downloader(log: Log()), other = Downloader(log: Log())
        let runs = [(stopped, "a"), (other, "b")].map { downloader, name in
            let file = directory.appendingPathComponent(name)
            return Task { _ = try await downloader.download(url: server.url("/x"), to: file, connections: 1) }
        }
        try await eventually("a request") { isAsked.withLock { $0 } }
        stopped.cancel()
        let result = try await settled(runs[0], "the stopped download")
        XCTAssertThrowsError(try result.get()) {
            guard case DownloadError.cancelled = $0 else { return XCTFail("\($0)") }
        }
        mayAnswer.withLock { $0 = true }
        try await settled(runs[1], "the other download").get()
    }

    /// A proxy of the mirror drops the header, or the server has none.
    func testRangesAreAskedForUnlessTheServerSaysThatItHasNone() async throws {
        let file = Self.body(5000)
        for (said, asks) in [(nil, true), ("bytes", true), ("none", false), ("None", false)] as [(String?, Bool)] {
            let ranges = Locked<[String?]>([])
            let server = try LoopbackServer { request in
                if request.method == "GET" {
                    ranges.withLock { $0.append(request.header("Range")) }
                    if asks { return .serving(file, to: request) }
                }
                let headers = [("Content-Length", "5000"), ("Last-Modified", LoopbackReply.modified)]
                return .init(status: 200, headers: headers + (said.map { [("Accept-Ranges", $0)] } ?? []), body: file)
            }
            addTeardownBlock { server.stop() }
            let files = PartFiles(destination: directory.appendingPathComponent("file"))
            try files.keepLayout(size: 5000, count: 2, lastModified: LoopbackReply.modified)
            try FileTools.write(file.prefix(2500), to: files.part(0))
            let got = try await fetch(server, "/x", connections: 2)
            XCTAssertEqual(got, file)
            XCTAssertEqual(ranges.withLock { $0 }, asks ? ["bytes=2500-4999"] : [nil], said ?? "")
        }
    }

    /// A compressed answer has another size and other bytes.
    func testTheFileIsAskedForAsItIs() async throws {
        let file = Self.body(5000), encodings = Locked<Set<String>>([])
        let server = try LoopbackServer { request in
            encodings.withLock { _ = $0.insert(request.header("Accept-Encoding") ?? "") }
            return .serving(file, to: request)
        }
        addTeardownBlock { server.stop() }
        _ = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(encodings.withLock { $0 }, ["identity"])
    }

    /// The parts of a stopped join are on disk, in the joined file or in their own.
    func testAJoinGoesOnWithoutAnotherByteFetched() async throws {
        let file = Self.body(5000), gets = Counter()
        let server = try LoopbackServer { request in
            if request.method == "GET" { gets.increment() }
            return .serving(file, to: request)
        }
        addTeardownBlock { server.stop() }
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        try files.keepLayout(size: 5000, count: 2, lastModified: LoopbackReply.modified)
        let plan = [(0, 0..<2500), (1, 2500..<5000)].map { index, bytes in
            RangeSessionPart(
                index: index,
                start: Int64(bytes.lowerBound),
                end: Int64(bytes.upperBound - 1),
                url: files.part(index)
            )
        }
        try FileTools.write(file.prefix(2500), to: files.part(0))
        try FileTools.write(file.suffix(2500), to: files.part(1))
        XCTAssertThrowsError(try files.assemble(plan) { true })
        XCTAssertFalse(FileTools.exists(files.part(0)))
        let got = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(got, file)
        XCTAssertEqual(gets.value, 0)
    }

    /// The outage begins between 2 files, and the 4th try after 14 s is still in it. For an unknown
    /// server there is no 5th.
    func testTheSizeIsAskedForAsLongAsTheBytesAre() async throws {
        let file = Self.body(100), start = ProcessInfo.processInfo.systemUptime
        let server = try LoopbackServer { request in
            let isAway = ProcessInfo.processInfo.systemUptime - start < 14.5
            if request.method == "HEAD", isAway { return .init(status: 0, isDropped: true) }
            return .serving(file, to: request)
        }
        addTeardownBlock { server.stop() }
        let known = ServerRecord()
        known.answerCame(from: server.url("/x"))
        let got = try await fetch(server, "/x", connections: 1, with: Downloader(log: Log(), server: known))
        XCTAssertEqual(got, file)
    }

    /// The next failure is of a server that answered.
    func testAByteIsAnAnswer() async throws {
        let file = Self.body(6), record = ServerRecord(), known = Locked<[Bool]>([]), address = Locked<URL?>(nil)
        let server = try LoopbackServer { request in
            known.withLock { $0.append(address.withLock { $0.map(record.hasAnswered) } ?? false) }
            guard request.header("Range") == "bytes=0-5" else { return .serving(file, to: request) }
            let headers = [("Content-Length", "1"), ("Content-Range", "bytes 0-0/6")]
            return .init(status: 206, headers: headers, body: file.prefix(1))
        }
        addTeardownBlock { server.stop() }
        address.withLock { $0 = server.url("/x") }
        try await Downloader(log: Log(), server: record)
            .download(
                url: server.url("/x"),
                from: 0,
                count: 6,
                to: directory.appendingPathComponent("range"),
                locking: false
            )
        XCTAssertEqual(known.withLock { $0 }, [false, true])
    }

    /// The wait is not longer for a server that has answered.
    func testAnErrorInPlaceOfTheSizeIsBorneAFewTimes() async throws {
        let asked = Counter(), known = ServerRecord()
        let server = try LoopbackServer { _ in
            asked.increment()
            return .init(status: 503, headers: [("Content-Length", "0")])
        }
        addTeardownBlock { server.stop() }
        known.answerCame(from: server.url("/x"))
        do {
            _ = try await fetch(server, "/x", connections: 1, with: Downloader(log: Log(), server: known))
            XCTFail("503 each time")
        } catch {
            guard case DownloadError.badStatus(503, _) = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(asked.value, 1 + Retry.tries)
    }

    /// Also a missing file. The next one may be in an outage.
    func testAnyAnswerMakesTheServerKnown() async throws {
        let record = ServerRecord(), address = Locked<URL?>(nil), isKnown = Locked(false)
        let server = try LoopbackServer { request in
            if request.method == "GET", let url = address.withLock({ $0 }) {
                isKnown.withLock { $0 = record.hasAnswered(url) }
            }
            return request.path == "/x" ? .serving(Self.body(10), to: request) : .init(status: 404)
        }
        addTeardownBlock { server.stop() }
        address.withLock { $0 = server.url("/x") }
        _ = try await fetch(server, "/x", connections: 1, with: Downloader(log: Log(), server: record))
        XCTAssertTrue(isKnown.withLock { $0 }, "by its size")
        let other = ServerRecord()
        _ = try? await fetch(server, "/none", connections: 1, with: Downloader(log: Log(), server: other))
        XCTAssertTrue(other.hasAnswered(server.url("/none")))
    }

    /// Each request may go to another one.
    func testServersThatDateAFileDifferentlyStillGiveIt() async throws {
        let file = Self.body(5000), asked = Counter()
        let server = try LoopbackServer { request in
            asked.increment()
            var reply = LoopbackReply.serving(file, to: request)
            reply.headers.removeAll { $0.0 == "Last-Modified" }
            reply.headers.append(("Last-Modified", "Tue, 01 Dec 2026 10:00:\(asked.value % 50 + 10) GMT"))
            return reply
        }
        addTeardownBlock { server.stop() }
        let got = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(got, file)
    }

    /// It has no length. Received whole, it would fill the disk.
    func testNoMoreBytesAreWrittenThanThePartHas() async throws {
        let file = Self.body(5000), other = Self.body(20_000_000)
        let server = try LoopbackServer { request in
            guard request.method != "HEAD" else {
                return .init(status: 200, headers: [("Content-Length", "5000"), ("Accept-Ranges", "none")], body: file)
            }
            return .init(status: 200, headers: [], body: other)
        }
        addTeardownBlock { server.stop() }
        do {
            _ = try await fetch(server, "/x", connections: 1)
            XCTFail("it is taken for the file")
        } catch {
            guard case DownloadError.wrongLength(expected: 5000, let got) = error else { return XCTFail("\(error)") }
            XCTAssertLessThan(got, 20_000_000)
        }
        let left = FolderListing.contents(of: directory).map(FileTools.size)
        XCTAssertLessThanOrEqual(left.max() ?? 0, 5000)
    }

    /// It would be received whole and then refused by its length.
    func testAnAnswerOfAnotherLengthIsNotReceived() async throws {
        let file = Self.body(5000), other = Self.body(20_000_000)
        let server = try LoopbackServer { request in
            let body = request.method == "HEAD" ? file : other
            return .init(
                status: 200,
                headers: [("Content-Length", "\(body.count)"), ("Accept-Ranges", "none")],
                body: body,
                pause: 0.001
            )
        }
        addTeardownBlock { server.stop() }
        do {
            _ = try await fetch(server, "/x", connections: 1)
            XCTFail("it is taken for the file")
        } catch {
            guard case DownloadError.wrongLength(expected: 5000, got: 20_000_000) = error else {
                return XCTFail("\(error)")
            }
        }
        XCTAssertLessThan(server.sent.withLock { $0 }, other.count)
    }

    /// A request that waits in the session times out there after a minute.
    func testNoRequestWaitsForThoseOfAnotherDownload() async throws {
        let count = PartFiles.maxParts, file = Self.body(64_000), underWay = Counter(), deadline = Date() + 20
        let server = try LoopbackServer { request in
            if request.method == "GET" {
                underWay.increment()
                while underWay.value < 2 * count, Date() < deadline { usleep(10_000) }
            }
            return .serving(file, to: request)
        }
        addTeardownBlock { server.stop() }
        let folder = try XCTUnwrap(directory)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for name in ["a", "b"] {
                group.addTask {
                    try await Downloader(log: Log()).download(
                        url: server.url("/x"),
                        to: folder.appendingPathComponent(name),
                        connections: count
                    )
                }
            }
            try await group.waitForAll()
        }
        XCTAssertLessThan(Date(), deadline)
    }

    /// Stopped between the last byte and the move into place.
    func testARangeThatIsOnDiskIsNotAskedFor() async throws {
        let asked = Counter(), file = Self.body(100), destination = directory.appendingPathComponent("range")
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(file, to: request)
        }
        addTeardownBlock { server.stop() }
        try FileTools.write(file, to: PartFiles(destination: destination).part(0))
        try await Downloader(log: Log())
            .download(url: server.url("/x"), from: 0, count: 100, to: destination, locking: false)
        XCTAssertEqual(try Data(contentsOf: destination), file)
        XCTAssertEqual(asked.value, 0)
    }

    /// Several parts are refused at once, as they end. On Linux a cancel at the end of its task
    /// crashed the process.
    func testAServerThatIgnoresRangesIsNoDanger() async throws {
        let file = Self.body(100_000)
        let server = try LoopbackServer { _ in
            .init(status: 200, headers: [("Content-Length", "100000"), ("Accept-Ranges", "bytes")], body: file)
        }
        addTeardownBlock { server.stop() }
        let folder = directory!
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<8 {
                group.addTask {
                    let destination = folder.appendingPathComponent("\(index)")
                    try await Downloader(log: Log())
                        .download(url: server.url("/x"), to: destination, connections: 16, lockHeld: true)
                    XCTAssertEqual(try Data(contentsOf: destination), file)
                }
            }
            try await group.waitForAll()
        }
    }

    /// The bytes of an earlier run are not joined to it.
    func testAServerWithoutRangesGetsNoPartsOfAnEarlierRun() async throws {
        let file = Self.body(5000)
        let server = try LoopbackServer { _ in
            .init(status: 200, headers: [("Content-Length", "5000"), ("Accept-Ranges", "none")], body: file)
        }
        addTeardownBlock { server.stop() }
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        try files.keepLayout(size: 5000, count: 2)
        for index in 0...1 { try FileTools.write(Data(count: 100), to: files.part(index)) }
        let got = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(got, file)
        XCTAssertFalse(files.hasParts)
        XCTAssertFalse(FileTools.exists(files.layout))
    }

    func testAPartLongerThanItsRangeIsFetchedAgain() async throws {
        let file = Self.body(5000)
        let server = try LoopbackServer { .serving(file, to: $0) }
        addTeardownBlock { server.stop() }
        let files = PartFiles(destination: directory.appendingPathComponent("file"))
        try files.keepLayout(size: 5000, count: 2, lastModified: LoopbackReply.modified)
        try FileTools.write(Data(count: 2600), to: files.part(0))
        let got = try await fetch(server, "/x", connections: 2)
        XCTAssertEqual(got, file)
    }

    /// For the size and for the bytes.
    func testTheServerIsAskedAgainAfterThePauseItNames() async throws {
        let file = Self.body(100), asked = Counter(), pauses = Locked<[Int]>([])
        let server = try LoopbackServer { request in
            asked.increment()
            guard asked.value % 2 == 1 else { return .serving(file, to: request) }
            return .init(status: 503, headers: [("Content-Length", "0"), ("Retry-After", "\(50 + asked.value)")])
        }
        addTeardownBlock { server.stop() }
        let downloader = Downloader(log: Log()) { seconds in pauses.withLock { $0.append(seconds) } }
        let got = try await fetch(server, "/x", connections: 1, with: downloader)
        XCTAssertEqual(got, file)
        XCTAssertEqual(pauses.withLock { $0 }, [51, 53])
    }

    /// The clock of this computer may differ.
    func testADateToAskAgainAtIsOfTheServersClock() async throws {
        let file = Self.body(100), asked = Counter(), pauses = Locked<[Int]>([])
        let server = try LoopbackServer { request in
            asked.increment()
            guard asked.value == 1 else { return .serving(file, to: request) }
            return .init(
                status: 503,
                headers: [
                    ("Content-Length", "0"), ("Date", "Fri, 04 Sep 2026 12:27:24 GMT"),
                    ("Retry-After", "Fri, 04 Sep 2026 12:28:14 GMT")
                ]
            )
        }
        addTeardownBlock { server.stop() }
        let downloader = Downloader(log: Log()) { seconds in pauses.withLock { $0.append(seconds) } }
        _ = try await fetch(server, "/x", connections: 1, with: downloader)
        XCTAssertEqual(pauses.withLock { $0 }, [50])
    }
}
#endif
