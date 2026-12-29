import Foundation

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif os(Windows)
import ucrt
#endif

/// The time zone of displayed times.
enum LocalTime {
    /// On Windows `TimeZone.current` is UTC, as Foundation has no zones there. The current offset
    /// of the C runtime is used, without the rules of the zone for the past.
    static let zone: TimeZone = resolve()

    private static func resolve() -> TimeZone {
        #if os(Windows)
        // The difference between 1 moment read as UTC and as local time.
        var now = time_t()
        time(&now)
        var utc = tm()
        guard gmtime_s(&utc, &now) == 0 else { return TimeZone.current }
        // Daylight saving is determined by the runtime.
        utc.tm_isdst = -1
        let asLocal = mktime(&utc)
        guard asLocal != -1 else { return TimeZone.current }
        let offset = Int(now - asLocal)
        // No zone is more than 14 hours from UTC.
        guard abs(offset) <= 14 * 3600, let zone = TimeZone(secondsFromGMT: offset) else {
            return TimeZone.current
        }
        return zone
        #else
        return TimeZone.current
        #endif
    }
}
