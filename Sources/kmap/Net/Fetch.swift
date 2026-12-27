import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Small requests: a GET, a timeout, the body on a 2xx and an error otherwise. For indexes, lists,
/// checksums and outlines; files go through `Downloader`.
enum Fetch {
    static let timeout: TimeInterval = 30
    private static let briefTimeout: TimeInterval = 10
    private static let lanes = RequestLanes(
        atOnce: URLSession.shared.configuration.httpMaximumConnectionsPerHost
    )

    /// Throws `DownloadError.badStatus` outside 2xx.
    static func data(_ url: URL, timeout: TimeInterval = timeout) async throws -> Data {
        // Not from the local cache: a checksum requested again would be the same answer.
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.timeoutInterval = timeout
        return try await data(request)
    }

    /// A small file that a build can do without: requested twice, as a server that hangs on it must
    /// not hold the build for minutes.
    static func briefly(_ url: URL) async throws -> Data {
        try await Retry.repeating(attempts: 1) { try await data(url, timeout: briefTimeout) }
    }

    static func data(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await answer(to: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw DownloadError.badStatus(http.statusCode)
        }
        return data
    }

    /// In place of `URLSession.data(for:)`, which on Linux may never end when its Task is
    /// cancelled. A stop ends the wait at once.
    static func answer(to request: URLRequest) async throws -> (Data, URLResponse) {
        try Network.ensureOpen(request.url)
        try await lanes.enter(request.url, timeout: request.timeoutInterval)
        // The place is the connection's: after a stop it may go on for a while.
        let answer = FetchAnswer { lanes.leave(request.url, after: $0) }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { answer.wait($0, for: request) }
        } onCancel: {
            answer.stop()
        }
    }

    /// As UTF-8. Nil on any error.
    static func text(_ url: URL, timeout: TimeInterval = timeout) async -> String? {
        guard let data = try? await data(url, timeout: timeout) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
