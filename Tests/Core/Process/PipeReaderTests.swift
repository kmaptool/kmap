import XCTest

@testable import kmap

final class PipeReaderTests: XCTestCase {
    #if !os(Windows)
    /// As the program does.
    override func setUp() { signal(SIGPIPE, SIG_IGN) }
    #endif

    private func reader() -> (PipeReader, Locked<Data>) {
        let taken = Locked(Data())
        return (PipeReader { data in taken.withLock { $0.append(data) } }, taken)
    }

    /// The writing end stays open, as a grandchild would leave it.
    func testWhatIsStillInThePipeIsTakenAtTheEnd() throws {
        let (reader, taken) = reader()
        reader.start()
        let writing = reader.pipe.fileHandleForWriting
        for _ in 0..<50 { try writing.write(contentsOf: Data("line\n".utf8)) }
        reader.finish(reading: true)
        XCTAssertEqual(taken.withLock { $0.count }, 250)
        withExtendedLifetime(writing) {}
    }

    /// A grandchild may print without end, and faster than it is read.
    func testAWriterThatGoesOnIsNotWaitedFor() {
        let reader = PipeReader { _ in Thread.sleep(forTimeInterval: 0.002) }
        reader.start()
        let (isOver, finished) = (Locked(false), DispatchSemaphore(value: 0))
        Thread { [writing = reader.pipe.fileHandleForWriting] in
            let line = Data(count: 16_384)
            while !isOver.withLock({ $0 }), (try? writing.write(contentsOf: line)) != nil {}
        }
        .start()
        Thread.sleep(forTimeInterval: 0.1)
        Thread {
            reader.finish(reading: true)
            finished.signal()
        }
        .start()
        XCTAssertEqual(finished.wait(timeout: .now() + 10), .success)
        isOver.withLock { $0 = true }
    }

    func testAStoppedReadTakesNothingMore() throws {
        let (reader, taken) = reader()
        reader.start()
        reader.finish(reading: false)
        try? reader.pipe.fileHandleForWriting.write(contentsOf: Data("line".utf8))
        Thread.sleep(forTimeInterval: 0.1)
        XCTAssertEqual(taken.withLock { $0.count }, 0)
    }

    #if !os(Windows)
    /// On Linux the sources of libdispatch bring the process down now and then.
    func testManyPipesAreReadAndClosedAtOnce() {
        DispatchQueue.concurrentPerform(iterations: 8) { lane in
            for round in 0..<400 {
                let reader = PipeReader { _ in }
                reader.start()
                let writing = reader.pipe.fileHandleForWriting
                DispatchQueue.global().async {
                    try? writing.write(contentsOf: Data("line".utf8))
                    try? writing.close()
                }
                usleep(UInt32((round &* 7 &+ lane) % 90))
                reader.finish(reading: round % 2 == 0)
            }
        }
    }

    /// No descriptor stays behind.
    func testEachReaderClosesItsFile() async throws {
        func open() -> Int { (0..<4096).filter { fcntl($0, F_GETFD) != -1 }.count }
        let before = open()
        for _ in 0..<60 {
            let reader = PipeReader { _ in }
            reader.start()
            try reader.pipe.fileHandleForWriting.close()
            reader.finish(reading: true)
        }
        try await eventually("the files to be closed") { open() <= before + 2 }
    }
    #endif

    /// The reader is busy with the line before.
    func testWhatComesWhileALineIsTakenIsNotLost() throws {
        let taken = Locked(Data())
        let reader = PipeReader { data in
            taken.withLock { $0.append(data) }
            Thread.sleep(forTimeInterval: 0.2)
        }
        reader.start()
        let writing = reader.pipe.fileHandleForWriting
        try writing.write(contentsOf: Data("a".utf8))
        Thread.sleep(forTimeInterval: 0.05)
        try writing.write(contentsOf: Data("b".utf8))
        reader.finish(reading: true)
        XCTAssertEqual(taken.withLock { $0 }, Data("ab".utf8))
    }
}
