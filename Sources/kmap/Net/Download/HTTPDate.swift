import Foundation

/// A date of HTTP, in English in any locale.
enum HTTPDate {
    /// RFC 1123, RFC 850 and asctime.
    private static let formats = [
        "EEE, dd MMM yyyy HH:mm:ss zzz", "EEEE, dd-MMM-yy HH:mm:ss zzz", "EEE MMM d HH:mm:ss yyyy"
    ]

    /// The seconds of a `Retry-After`: a number, or a date.
    /// - Parameter now: by the clock of the server.
    static func seconds(until header: String, from now: Date) -> Int? {
        if let seconds = Int(header.trimmingCharacters(in: .whitespaces)) { return max(0, seconds) }
        return date(of: header).map { Int(max(0, $0.timeIntervalSince(now)).rounded(.up)) }
    }

    static func date(of header: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        return formats.firstResult { format in
            formatter.dateFormat = format
            return formatter.date(from: header.trimmingCharacters(in: .whitespaces))
        }
    }
}
