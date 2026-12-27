import Foundation

struct ElevationProgressState {
    var fetched = false
    var hasConverted = false
    /// The cells to convert, by the number of the source.
    var conversions: [Int: Int] = [:]
    /// The source under way.
    var source = 0
    /// Of it.
    var converted = 0
}
