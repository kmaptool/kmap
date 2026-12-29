import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum DownloadError: Error, LocalizedError {
    /// - Parameter retryAfter: the seconds in the `Retry-After` of the server.
    case badStatus(Int, retryAfter: Int? = nil)
    case rangesIgnored
    /// The copy on the server was replaced, as a part has the size of another file.
    case changedMeanwhile
    case noContentLength
    case checksumMismatch(expected: String, got: String)
    /// Another number of bytes than the server announced.
    case wrongLength(expected: Int64, got: Int64)
    /// A file of another kind than requested, as the page of a network that needs a login.
    case wrongKind(String)
    case cancelled
    case io(String)

    var errorDescription: String? {
        switch self {
        case .badStatus(let code, _): return t("server returned HTTP %d", code)
        case .rangesIgnored: return t("the requested part of the file was not received")
        case .changedMeanwhile: return t("the file changed on the server while it downloaded")
        case .noContentLength: return t("server did not report a file size")
        case .checksumMismatch(let e, let g):
            return t("MD5 mismatch — expected %1$@, got %2$@", e, g)
        case .wrongLength(let expected, let got):
            return t("wrong size: %1$@ bytes instead of %2$@", String(got), String(expected))
        case .wrongKind(let name): return t("%@: the response is not the requested file", name)
        case .cancelled: return t("cancelled")
        case .io(let m): return m
        }
    }

    static func badStatus(of answer: HTTPURLResponse) -> DownloadError {
        // The clock of this computer may be wrong.
        let now = answer.value(forHTTPHeaderField: "Date").flatMap(HTTPDate.date) ?? Date()
        let pause = answer.value(forHTTPHeaderField: "Retry-After").flatMap { HTTPDate.seconds(until: $0, from: now) }
        return .badStatus(answer.statusCode, retryAfter: pause)
    }

    /// Whether the same request may get another answer later.
    static func isPassing(status: Int) -> Bool {
        [408, 425, 429].contains(status) || (500...599).contains(status)
    }

    /// The pause requested by the server, in seconds.
    static func retryAfter(_ error: Error) -> Int? {
        if case DownloadError.badStatus(_, let seconds) = error { return seconds }
        return nil
    }

    /// Whether a server was reached, whatever the answer.
    static func isAnswer(_ error: Error) -> Bool {
        switch error {
        case DownloadError.badStatus, DownloadError.rangesIgnored: return true
        default: return isOfTheFile(error)
        }
    }

    /// Whether the server refuses only this file. It may give others.
    static func isOfTheFile(_ error: Error) -> Bool {
        switch error {
        case DownloadError.badStatus(let code, _):
            // 401 and 407 are of the client.
            return !isPassing(status: code) && ![401, 407].contains(code)
        case DownloadError.noContentLength, DownloadError.changedMeanwhile, DownloadError.checksumMismatch,
            DownloadError.wrongLength, DownloadError.wrongKind:
            return true
        default:
            return isRedirectLoop(error)
        }
    }

    /// By domain and code: on Linux the error is an NSError that may not cast to URLError.
    static func isRedirectLoop(_ error: Error) -> Bool {
        let found = error as NSError
        return found.domain == NSURLErrorDomain && found.code == URLError.Code.httpTooManyRedirects.rawValue
    }
}
