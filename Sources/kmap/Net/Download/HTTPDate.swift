import Foundation

/// A date of HTTP, in English whatever the locale.
enum HTTPDate {
    /// RFC 1123, RFC 850 and asctime.
    private static let formats = [
        "EEE, dd MMM yyyy HH:mm:ss zzz", "EEEE, dd-MMM-yy HH:mm:ss zzz", "EEE MMM d HH:mm:ss yyyy"
    ]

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
