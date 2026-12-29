import Foundation

/// The first bytes of an `.img`.
enum ImgHead {
    private static let signatureOffset = 0x10
    /// 2 bytes of the year, then the month, the day, the hour, the minute and the second.
    private static let dateOffset = 0x39

    static func hasSignature(_ bytes: some Collection<UInt8>) -> Bool {
        bytes.dropFirst(signatureOffset).starts(with: "DSKIMG".utf8)
    }

    /// When the file was made, in seconds since 1970. The clock of the computer, taken for UTC.
    static func made(_ url: URL) -> Int64? {
        guard let head = read(dateOffset + 7, of: url), head.count == dateOffset + 7 else { return nil }
        let date = [UInt8](head[dateOffset...]).map(Int.init)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = DateComponents(
            calendar: calendar,
            year: date[0] | date[1] << 8,
            month: date[2],
            day: date[3],
            hour: date[4],
            minute: date[5],
            second: date[6]
        )
        return parts.isValidDate ? parts.date.map { Int64($0.timeIntervalSince1970) } : nil
    }

    static func read(_ count: Int, of url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: count)
    }
}
