#if !os(Windows)
import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// On a thread of its own: on Linux the sources of libdispatch, which `FileHandle` uses too, may
/// trap as they are cancelled.
final class POSIXPipeReader: @unchecked Sendable {
    private static let chunk = 64 * 1024

    #if canImport(Darwin)
    /// FIONREAD, a macro Swift does not import.
    private static let bytesWaiting: UInt = 0x4004_667F
    #else
    private static let bytesWaiting = UInt(FIONREAD)
    #endif

    let pipe = Pipe()

    /// A byte in it ends the wait for input.
    private let wake = Pipe()
    private let ended = DispatchSemaphore(value: 0)
    private let take: (Data) -> Void
    private var isStarted = false

    init(_ take: @escaping (Data) -> Void) { self.take = take }

    private var file: Int32 { pipe.fileHandleForReading.fileDescriptor }

    func start() {
        // Without a way to wake it the thread would never end.
        guard file >= 0, wake.fileHandleForWriting.fileDescriptor >= 0 else { return }
        isStarted = true
        _ = fcntl(file, F_SETFL, fcntl(file, F_GETFL, 0) | O_NONBLOCK)
        Thread { [self] in
            while waitForInput(), takeNext() != 0 {}
            ended.signal()
        }
        .start()
    }

    /// The end of the file is not waited for: a grandchild may hold the pipe open.
    /// - Parameter reading: take what is still in the pipe.
    func finish(reading: Bool) {
        guard isStarted else { return }
        isStarted = false
        try? wake.fileHandleForWriting.write(contentsOf: Data([0]))
        ended.wait()
        if reading { takeWaiting() }
        for handle in [pipe.fileHandleForReading, wake.fileHandleForReading, wake.fileHandleForWriting] {
            try? handle.close()
        }
    }

    /// Returns false once the reader is being finished.
    private func waitForInput() -> Bool {
        var files = [file, wake.fileHandleForReading.fileDescriptor].map {
            pollfd(fd: $0, events: Int16(POLLIN), revents: 0)
        }
        while poll(&files, 2, -1) < 0 {
            guard errno == EINTR else { return false }
        }
        return files[1].revents == 0
    }

    /// No more than there is now: a grandchild may write without end.
    private func takeWaiting() {
        var waiting: Int32 = 0
        guard ioctl(file, Self.bytesWaiting, &waiting) == 0 else { return }
        var left = Int(waiting)
        while left > 0 {
            let count = takeNext(atMost: left)
            guard count > 0 else { return }
            left -= count
        }
    }

    /// Returns the bytes taken: 0 at the end of the file, below 0 for an empty pipe.
    private func takeNext(atMost limit: Int = chunk) -> Int {
        var buffer = [UInt8](repeating: 0, count: min(limit, Self.chunk))
        let count = buffer.withUnsafeMutableBytes { read(file, $0.baseAddress, $0.count) }
        if count > 0 { take(Data(buffer[0..<count])) }
        return count
    }
}
#endif
