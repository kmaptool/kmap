import Foundation

enum Fmt {
    /// In decimal units: "1.40 GB", "812.0 MB", "43 kB", "7 B". The unit is that of the rounded
    /// number: 999 600 bytes are "1.0 MB".
    static func bytes(_ n: Int64) -> String {
        let v = Double(n)
        switch v {
        case ..<1_000: return "\(n) B"
        case ..<999_500: return String(format: "%.0f kB", v / 1_000)
        case ..<999_950_000: return String(format: "%.1f MB", v / 1_000_000)
        default: return String(format: "%.2f GB", v / 1_000_000_000)
        }
    }

    /// "12.4/64 GB", in binary gigabytes.
    static func memory(used: UInt64, total: UInt64) -> String {
        let gigabyte = 1_073_741_824.0
        return String(format: "%.1f/%.0f ", Double(used) / gigabyte, Double(total) / gigabyte) + t("GB")
    }

    static func rate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond > 0 else { return "—" }
        return bytes(Int64(bytesPerSecond)) + "/s"
    }

    /// "48s", "4m 12s" or "1h 03m". A dash from 48 hours on.
    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < 60 * 60 * 48 else { return "—" }
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(String(format: "%02d", s % 60))s" }
        return "\(s / 3600)h \(String(format: "%02d", (s % 3600) / 60))m"
    }

    static func percent(_ fraction: Double) -> String {
        guard fraction.isFinite else { return "  0%" }
        return String(format: "%3.0f%%", max(0, min(1, fraction)) * 100)
    }

    static func coord(_ value: Double, lat: Bool) -> String {
        let suffix = lat ? (value >= 0 ? "N" : "S") : (value >= 0 ? "E" : "W")
        return String(format: "%.2f°%@", abs(value), suffix)
    }

    static func day(_ date: Date) -> String {
        fixed("yyyy-MM-dd").string(from: date)
    }

    static func timestamp(_ date: Date) -> String {
        fixed("yyyy-MM-dd HH:mm").string(from: date)
    }

    static func clock(_ date: Date = Date()) -> String {
        fixed("HH:mm:ss").string(from: date)
    }

    /// In a fixed locale, as `yyyy` is another year in a Thai or a Japanese calendar.
    private static func fixed(_ pattern: String) -> DateFormatter {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = pattern
        df.timeZone = LocalTime.zone
        return df
    }
}
