#if os(Windows)
import Foundation
import WinSDK

final class WindowsPipeReader: @unchecked Sendable {
    private static let chunk = 64 * 1024

    let pipe = Pipe()

    private let lock = NSLock()
    private let take: (Data) -> Void
    private var isFinished = false

    init(_ take: @escaping (Data) -> Void) { self.take = take }

    /// Kept alive by the pipe until `finish`.
    func start() {
        pipe.fileHandleForReading.readabilityHandler = { [self] handle in
            lock.withLock {
                guard !isFinished else { return }
                let data = handle.availableData
                // At the end of the file the handler would be called without end.
                if data.isEmpty { handle.readabilityHandler = nil } else { take(data) }
            }
        }
    }

    /// The end of the file is not waited for: a grandchild may hold the pipe open.
    /// - Parameter reading: take what is still in the pipe.
    func finish(reading: Bool) {
        let handle = pipe.fileHandleForReading
        // A call may be under way: the lock waits for it.
        handle.readabilityHandler = nil
        lock.withLock {
            isFinished = true
            if reading { takeWaiting(handle._handle) }
        }
        try? handle.close()
    }

    /// No more than there is now: a grandchild may write without end, or a read wait for it.
    private func takeWaiting(_ pipe: HANDLE) {
        guard pipe != INVALID_HANDLE_VALUE else { return }
        var buffer = [UInt8](repeating: 0, count: Self.chunk)
        var waiting: DWORD = 0
        guard PeekNamedPipe(pipe, nil, 0, nil, &waiting, nil) else { return }
        while waiting > 0 {
            var read: DWORD = 0
            let wanted = min(waiting, DWORD(buffer.count))
            let ok = buffer.withUnsafeMutableBytes { ReadFile(pipe, $0.baseAddress, wanted, &read, nil) }
            guard ok, read > 0 else { return }
            take(Data(buffer[0..<Int(read)]))
            waiting -= read
        }
    }
}
#endif
