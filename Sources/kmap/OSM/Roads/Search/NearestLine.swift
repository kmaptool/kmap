import Foundation

/// The segment nearest to a loose end.
struct NearestLine {
    /// By index.
    let way: Int32
    /// The number of its first point.
    let segment: Int32
    /// Metres.
    let distance: Double
}
