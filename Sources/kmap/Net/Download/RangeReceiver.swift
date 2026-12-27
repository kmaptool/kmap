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
        /// The bytes that the part still takes.
        var room: Int64
        var waiter: CheckedContinuation<Void, Error>?
        /// How the task ended, where nobody waited for it yet.
        var end: Result<Void, Error>?
        /// Why the task was cancelled in here, which its own error lacks.
        var failure: Error?
        /// Whether its answer was taken. Linux's FoundationNetworking passes on the body of a
        /// refused answer too, which would be added to the part.
        var accepted = false
    }

    /// The queue of the session, on which the end of a task is reported. On Linux and Windows a cancel on
    /// another one that meets the end of the task ends the process. One in the thread of the caller
    /// waits for the session, and the session may wait for a lock of the caller.
    let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        return queue
    }()

    /// By `URLSessionTask.taskIdentifier`.
    private let transfers = Locked<[Int: Transfer]>([:])

    /// To be called before the task can end, and `end(of:)` once after it.
    /// - Parameter room: the bytes that the part still takes.
    func expect(
        _ task: URLSessionTask,
        of part: RangeSessionPart,
        _ progress: DownloadProgress,
        into handle: FileHandle,
        room: Int64
    ) {
        let transfer = Transfer(part: part, progress: progress, handle: handle, room: room)
        transfers.withLock { $0[task.taskIdentifier] = transfer }
    }

    /// Ends a task with an error in place of its own.
    func stop(_ task: URLSessionTask, with error: Error) {
        transfers.withLock { transfers in
            if transfers[task.taskIdentifier]?.failure == nil { transfers[task.taskIdentifier]?.failure = error }
        }
        queue.addOperation { task.cancel() }
    }

    /// Waits for the end of a task. A task cancelled before this has ended already.
    /// - Parameter begin: called when the wait is on.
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

    /// On Linux and Windows an answer for a task already cancelled ends the process. A stop cancels
    /// after the lock, so an answer given under it comes first.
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
        // The write happens outside the lock: the delegate queue is serial, so one task's
        // bytes arrive in order and nothing else touches its handle.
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
            let refusal = refusal(of: http, to: dataTask.originalRequest?.value(forHTTPHeaderField: "Range"), part)
        {
            // On Linux and Windows `.cancel` stops nothing, and the body would come whole.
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

    /// A page in place of the file, or another copy. Received whole, it would be refused by its
    /// length.
    private func refusal(ofWhole http: HTTPURLResponse, _ part: RangeSessionPart) -> DownloadError? {
        // The length of a packed answer is not that of the file.
        guard http.value(forHTTPHeaderField: "Content-Encoding") == nil else { return nil }
        let told = http.expectedContentLength
        return told < 0 || told == part.length ? nil : .wrongLength(expected: part.length, got: told)
    }

    /// Nil for an answer to take.
    /// - Parameter asked: the `Range` of the request.
    private func refusal(of http: HTTPURLResponse, to asked: String?, _ part: RangeSessionPart) -> DownloadError? {
        let status = http.statusCode
        // Bytes that the file no longer has: a shorter copy replaced it.
        if status == 416, asked != nil { return .changedMeanwhile }
        guard (200...299).contains(status) else { return .badStatus(status) }
        guard let asked else { return refusal(ofWhole: http, part) }
        // What is on disk is of the copy before. `If-Range` is answered with a 200 then; a server
        // that ignores it sends a 206 with the new date.
        if let sized = part.lastModified, let now = http.value(forHTTPHeaderField: "Last-Modified"),
            !RangeSession.sameModification(now, sized)
        {
            return .changedMeanwhile
        }
        // The whole file, or a page, which would be appended to the part.
        if status != 206 { return .rangesIgnored }
        guard let served = http.value(forHTTPHeaderField: "Content-Range") else { return nil }
        if let whole = RangeSession.wholeSize(in: served), !part.copy.isOf(size: whole) { return .changedMeanwhile }
        return RangeSession.serves(served, asked: asked) ? nil : .rangesIgnored
    }
}
