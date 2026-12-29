import Foundation

/// The names of an extract on a mirror: the dated one, `andorra-261224.osm.pbf`, and `-latest`, an
/// alias of the newest.
enum ExtractNames {
    private static let latestSuffix = "-latest.osm.pbf"
    private static let datedSuffix = ".osm.pbf"

    /// How many days back a dated file is looked for.
    private static let daysBack = 6

    /// Whether `url` is a dated file of the alias `latest`, on any host.
    static func isDated(_ url: URL, of latest: URL) -> Bool {
        guard let stem = stem(of: latest) else { return false }
        let name = url.lastPathComponent
        guard name.hasPrefix(stem + "-"), name.hasSuffix(datedSuffix) else { return false }
        let date = name.dropFirst(stem.count + 1).dropLast(datedSuffix.count)
        return date.count == 6 && date.allSatisfy(\.isNumber)
    }

    /// Those of the last days, newest first. The mirror dates its files in UTC.
    static func dated(for latest: URL, today: Date = Date()) -> [URL] {
        guard let stem = stem(of: latest) else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return (0...daysBack).compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day else { return nil }
            let date = String(format: "%02d%02d%02d", year % 100, month, dayOfMonth)
            return latest.deletingLastPathComponent().appendingPathComponent("\(stem)-\(date)\(datedSuffix)")
        }
    }

    /// The address of the checksum beside a file. A query stays at the end.
    static func checksum(of file: URL) -> URL? {
        var parts = URLComponents(url: file, resolvingAgainstBaseURL: true)
        parts?.percentEncodedPath += ".md5"
        return parts?.url
    }

    private static func stem(of latest: URL) -> String? {
        let name = latest.lastPathComponent
        return name.hasSuffix(latestSuffix) ? String(name.dropLast(latestSuffix.count)) : nil
    }
}
