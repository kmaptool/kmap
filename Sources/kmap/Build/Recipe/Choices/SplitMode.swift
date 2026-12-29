import Foundation

/// How a map is cut into files. The tiles, their ids and the routing graph are the same in every
/// mode.
enum SplitMode: Equatable {
    /// As few files as the file size limit of FAT32 allows, by the sizes of the compiled tiles.
    case fitCard
    /// 1 file per region.
    case perRegion
    /// 1 file per country, with all its regions.
    case perCountry
    /// This many files of about equal size.
    case count(Int)

    /// Enough for a continent.
    static let mostParts = 64

    init(settingsID: String, count: Int) {
        switch settingsID {
        case "region": self = .perRegion
        case "country": self = .perCountry
        case "custom": self = .count(max(1, count))
        default: self = .fitCard
        }
    }

    /// The word in the settings file. The number is stored apart.
    var settingsID: String {
        switch self {
        case .fitCard: return "fit"
        case .perRegion: return "region"
        case .perCountry: return "country"
        case .count: return "custom"
        }
    }

    var fileCount: Int {
        if case .count(let n) = self { return max(1, n) }
        return 0
    }

    var label: String {
        switch self {
        case .fitCard: return t("automatic — as few as fit a card")
        case .perRegion: return t("one per region")
        case .perCountry: return t("one per country")
        case .count(let n): return tn("%d file(s)", n)
        }
    }
}
