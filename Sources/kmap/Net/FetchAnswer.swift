import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The answer to 1 small request, or the stop that came before it.
final class FetchAnswer: Sendable {
    private struct Wait {
        var waiter: CheckedContinuation<(Data, URLResponse), Error>?
        var task: URLSessionTask?
        var isStopped = false
    }

    private let state = Locked(Wait())
    private let ended: @Sendable (Error?) -> Void

    /// - Parameter ended: called once, when the request is over or was not begun.
    init(ended: @escaping @Sendable (Error?) -> Void) { self.ended = ended }

    func wait(_ waiter: CheckedContinuation<(Data, URLResponse), Error>, for request: URLRequest) {
        let task = URLSession.shared.dataTask(with: request) { [ended] data, response, error in
            ended(error)
            if let response, error == nil {
                self.take()?.resume(returning: (data ?? Data(), response))
            } else {
                self.take()?.resume(throwing: error ?? URLError(.badServerResponse))
            }
        }
        let isStopped = state.withLock { state in
            if !state.isStopped { (state.waiter, state.task) = (waiter, task) }
            return state.isStopped
        }
        guard isStopped else { return task.resume() }
        ended(URLError(.cancelled))
        waiter.resume(throwing: URLError(.cancelled))
    }

    /// On Linux and Windows the request is left to end within its timeout: a cancel that meets the
    /// end of a request ends the process.
    func stop() {
        state.withLock { $0.isStopped = true }
        take()?.resume(throwing: URLError(.cancelled))
        #if !canImport(FoundationNetworking)
        state.withLock { $0.task }?.cancel()
        #endif
    }

    /// Once: the end of the request and a stop may meet.
    private func take() -> CheckedContinuation<(Data, URLResponse), Error>? {
        state.withLock { state in
            defer { state.waiter = nil }
            return state.waiter
        }
    }
}
