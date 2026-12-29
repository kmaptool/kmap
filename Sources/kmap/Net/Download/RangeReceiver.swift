import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The delegate of the session: writes the bytes of each task to its part and resumes its caller.
final class RangeReceiver: NSObject, URLSessionDataDelegate, Sendable {
    /// 1 request in flight.
    private struct Transfer {
        let part: RangeSessionPart
        let progress: DownloadProgress
        let handle: FileHandle
        /// The free room in the part.
        var room: Int64
        let arrived: @Sendable () -> Void
        var waiter: CheckedContinuation<Void, Error>?
        /// The end of the task, where nothing waited for it yet.
        var end: Result<Void, Error>?
        /// The reason of a cancellation made here, which the error of the task lacks.
        var failure: Error?
        /// Whether the answer was accepted. FoundationNetworking on Linux passes on the body of a
        /// refused answer too, which would be added to the part.
        var accepted = false
    }

    /// The queue of the session, which reports the end of a task. On Linux and Windows a cancel on
    /// another queue crashes the process if it meets the end of the task. One in the thread of the
    /// caller may deadlock with the session.
    let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    /// By `URLSessionTask.taskIdentifier`.
    private let transfers = Locked<[Int: Transfer]>([:])

    /// To be called before the task can end, with `end(of:)` once after it.
    /// - Parameters:
    ///   - room: the free room in the part.
    ///   - arrived: called at each arrival of bytes.
    func expect(
        _ task: URLSessionTask,
        of part: RangeSessionPart,
        _ progress: DownloadProgress,
        into handle: FileHandle,
        room: Int64,
        arrived: @escaping @Sendable () -> Void = {}
    ) {
        let transfer = Transfer(part: part, progress: progress, handle: handle, room: room, arrived: arrived)
        transfers.withLock { $0[task.taskIdentifier] = transfer }
    }

    /// Ends a task with an error in place of its own.
    func stop(_ task: URLSessionTask, with error: Error) {
        transfers.withLock { transfers in
            if transfers[task.taskIdentifier]?.failure == nil { transfers[task.taskIdentifier]?.failure = error }
        }
        queue.addOperation { task.cancel() }
    }

    /// Waits for the end of a task, also of one already ended.
    /// - Parameter begin: called when the wait has started.
    func end(of task: URLSessionTask, begin: () -> Void) async throws {
        try await withCheckedThrowingContinuation { (waiter: CheckedContinuation<Void, Error>) in
            let end = transfers.withLock { transfers -> Result<Void, Error>? in
                if let end = transfers[task.taskIdentifier]?.end {
                    transfers[task.taskIdentifier] = nil
                    return end
                }
                transfers[task.taskIdentifier]?.waiter = waiter
                return nil
            }
            if let end { waiter.resume(with: end) } else { begin() }
        }
    }

    // MARK: URLSessionDataDelegate

    /// On Linux and Windows an answer for a cancelled task crashes the process. A stop cancels
    /// after the lock, so an answer under it comes first.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        transfers.withLock { transfers in
            if transfers[task.taskIdentifier]?.failure == nil { completionHandler(request) }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        // Written outside the lock. The delegate queue is serial, so the bytes of a task arrive in
        // order.
        let transfer = transfers.withLock { transfers -> Transfer? in
            transfers[dataTask.taskIdentifier]?.room -= Int64(data.count)
            return transfers[dataTask.taskIdentifier]
        }
        guard let transfer, transfer.accepted, transfer.failure == nil else { return }
        // An answer may come without its length.
        guard transfer.room >= 0 else {
            let length = transfer.part.length
            return stop(dataTask, with: DownloadError.wrongLength(expected: length, got: length - transfer.room))
        }
        do {
            try FileTools.naming(transfer.part.url) { try transfer.handle.write(contentsOf: data) }
            transfer.progress.advance(part: transfer.part.index, by: Int64(data.count))
            transfer.arrived()
        } catch {
            stop(dataTask, with: error)
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        if let http = response as? HTTPURLResponse,
            let part = transfers.withLock({ $0[dataTask.taskIdentifier]?.part }),
            let refusal = RangeAnswer(http, to: dataTask.originalRequest?.value(forHTTPHeaderField: "Range"), part)
                .refusal
        {
            // On Linux and Windows `.cancel` has no effect, and the whole body would arrive.
            stop(dataTask, with: refusal)
            return completionHandler(.cancel)
        }
        transfers.withLock { $0[dataTask.taskIdentifier]?.accepted = true }
        completionHandler(.allow)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        // Closed before the caller resumes, as it reads the length of the part. A network disk may
        // report only here that it is full.
        var closing: Error?
        if let done = transfers.withLock({ $0[task.taskIdentifier] }) {
            do { try FileTools.naming(done.part.url) { try done.handle.close() } } catch { closing = error }
        }
        let (waiter, end) = transfers.withLock {
            transfers -> (CheckedContinuation<Void, Error>?, Result<Void, Error>) in
            let transfer = transfers[task.taskIdentifier]
            let end = (transfer?.failure ?? error ?? closing).map { Result<Void, Error>.failure($0) } ?? .success(())
            if transfer?.waiter == nil {
                transfers[task.taskIdentifier]?.end = end
            } else {
                transfers[task.taskIdentifier] = nil
            }
            return (transfer?.waiter, end)
        }
        waiter?.resume(with: end)
    }
}
