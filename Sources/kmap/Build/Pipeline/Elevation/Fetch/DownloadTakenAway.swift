import Foundation

/// By another kmap with the same cache, before it was converted here.
struct DownloadTakenAway: LocalizedError {
    var errorDescription: String? { "the download was removed by another kmap process" }
}
