import Foundation

/// How often the data packs are checked. The boundaries alone are 2.5 GB.
enum ToolchainUpdates: String, Codable, CaseIterable {
    case everyBuild, weekly, monthly, halfYear, year, never

    var title: String {
        switch self {
        case .everyBuild: return t("every build")
        case .weekly: return t("once a week")
        case .monthly: return t("once a month")
        case .halfYear: return t("every six months")
        case .year: return t("once a year")
        case .never: return t("never")
        }
    }

    /// Nil for no checks at all.
    var interval: TimeInterval? {
        let day = TimeInterval.day
        switch self {
        case .everyBuild: return 0
        case .weekly: return 7 * day
        case .monthly: return 30 * day
        case .halfYear: return 182 * day
        case .year: return 365 * day
        case .never: return nil
        }
    }

    func stillGood(checked: Date?, now: Date = Date()) -> Bool {
        guard let interval else { return true }
        guard let checked else { return false }
        // One ahead of now is of a wrong clock.
        return (0..<interval).contains(now.timeIntervalSince(checked))
    }
}
