import Foundation

struct ContourCellTime {
    var name: String
    /// Seconds since the stage began.
    var start: Double
    var seconds: Double
    var points: Int

    var end: Double { start + seconds }
}
