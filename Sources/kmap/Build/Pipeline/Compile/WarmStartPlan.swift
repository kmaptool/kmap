import Foundation

struct WarmStartPlan: Equatable {
    var options: [String] = []
    /// Under a name of its own: 2 builds may record at once.
    var recording: URL?
    var cache: URL?
}
