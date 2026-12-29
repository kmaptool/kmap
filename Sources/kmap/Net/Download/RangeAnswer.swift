import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The answer to the request for a part.
struct RangeAnswer {
    private let http: HTTPURLResponse
    /// The `Range` of the request. Nil for the whole file.
    private let asked: String?
    private let part: RangeSessionPart

    init(_ http: HTTPURLResponse, to asked: String?, _ part: RangeSessionPart) {
        self.http = http
        self.asked = asked
        self.part = part
    }

    /// Nil for a good answer.
    var refusal: DownloadError? {
        let status = http.statusCode
        // A shorter copy replaced the file.
        if status == 416, asked != nil { return .changedMeanwhile }
        guard (200...299).contains(status) else { return .badStatus(of: http) }
        guard let asked else { return refusalOfWhole }
        // The bytes on disk are of the old copy. With `If-Range` the server returns a 200 then, and
        // one that ignores it a 206 with the new date.
        if let sized = part.lastModified, let now = http.value(forHTTPHeaderField: "Last-Modified"),
            !Self.sameModification(now, sized)
        {
            return .changedMeanwhile
        }
        // The whole file, or a page, would be appended to the part.
        if status != 206 { return .rangesIgnored }
        guard let served = http.value(forHTTPHeaderField: "Content-Range") else { return nil }
        if let whole = Self.wholeSize(in: served), !part.copy.isOf(size: whole) { return .changedMeanwhile }
        return Self.serves(served, asked: asked) ? nil : .rangesIgnored
    }

    /// A page in place of the file, or another copy. Refused now and not after the whole download.
    private var refusalOfWhole: DownloadError? {
        // The length of a compressed answer is not that of the file.
        guard http.value(forHTTPHeaderField: "Content-Encoding") == nil else { return nil }
        let told = http.expectedContentLength
        return told < 0 || told == part.length ? nil : .wrongLength(expected: part.length, got: told)
    }

    /// Whether 2 `Last-Modified` values are 1 moment. HTTP has 3 formats of a date, and servers
    /// behind 1 name may differ. Values that are not both dates are compared as text.
    static func sameModification(_ one: String, _ other: String) -> Bool {
        if one == other { return true }
        guard let first = HTTPDate.date(of: one), let second = HTTPDate.date(of: other) else { return false }
        return first == second
    }

    /// The size of the whole file in a `Content-Range` ("bytes 100-199/1000"), where given.
    static func wholeSize(in contentRange: String) -> Int64? {
        contentRange.split(separator: "/", maxSplits: 1).dropFirst().first.flatMap { Int64($0) }
    }

    /// Whether a `Content-Range` ("bytes 100-199/1000") matches the requested `Range`
    /// ("bytes=100-199" or "bytes=100-"): the same start, and no later end. True for one that does
    /// not parse.
    static func serves(_ contentRange: String, asked range: String) -> Bool {
        func bounds(_ text: Substring?) -> (from: Int64?, to: Int64?) {
            guard let text else { return (nil, nil) }
            let ends = text.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            return (ends.first.flatMap { Int64($0) }, ends.count > 1 ? Int64(ends[1]) : nil)
        }
        let asked = bounds(range.split(separator: "=").last)
        guard let servedText = contentRange.split(separator: " ").last else { return true }
        let halves = servedText.split(separator: "/", maxSplits: 1)
        let served = bounds(halves.first)
        guard let askedFrom = asked.from, let servedFrom = served.from else { return true }
        if askedFrom != servedFrom { return false }
        if let askedTo = asked.to, let servedTo = served.to, servedTo > askedTo { return false }
        return true
    }
}
