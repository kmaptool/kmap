import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The HEAD request of a file.
enum RemoteProbe {
    /// The file as it is. A compressed answer has another size and other bytes.
    static let identity = "identity"

    /// A healthy server answers in under a second. One that hangs is a broken proxy, and the next
    /// try may reach a good one, so 4 short waits are better than 1 long.
    private static let timeout: TimeInterval = 15

    /// `info`, retried with backoff for the errors `NetworkFault.isPassing` accepts.
    static func infoRetrying(of url: URL) async throws -> RemoteInfo {
        try await Retry.repeating { try await info(of: url) }
    }

    /// A HEAD, through redirects: the final URL, size, range support and `Last-Modified`.
    /// - Throws: `DownloadError.badStatus`, `.noContentLength`, or `.io`.
    static func info(of url: URL) async throws -> RemoteInfo {
        try await info(of: url, timeout: timeout)
    }

    static func info(of url: URL, timeout: TimeInterval) async throws -> RemoteInfo {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        // A page kept from an earlier answer would give its own size.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = timeout
        request.setValue(identity, forHTTPHeaderField: "Accept-Encoding")
        let (_, response) = try await Fetch.answer(to: request)
        guard let http = response as? HTTPURLResponse else {
            throw DownloadError.io("no HTTP response")
        }
        guard (200...299).contains(http.statusCode) else {
            throw DownloadError.badStatus(http.statusCode)
        }
        let size = http.expectedContentLength
        guard size > 0 else { throw DownloadError.noContentLength }
        return RemoteInfo(
            finalURL: http.url ?? url,
            size: size,
            ranges: RangeSupport(http.value(forHTTPHeaderField: "Accept-Ranges")),
            lastModified: http.value(forHTTPHeaderField: "Last-Modified")
        )
    }
}
