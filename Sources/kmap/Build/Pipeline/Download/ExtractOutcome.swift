import Foundation

struct ExtractOutcome {
    var fetched = false
    /// Downloaded or hashed. Otherwise the stage has no share of the bar.
    var worked = false
    var unreached = false
}
