import Foundation

enum RegionIndexError: Error, LocalizedError {
    case network(String)
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .network(let reason): return t("Could not fetch the Geofabrik index: %@", reason)
        case .malformed(let reason): return t("Geofabrik index is not in the expected format: %@", reason)
        }
    }
}
