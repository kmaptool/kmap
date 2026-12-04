import Foundation

struct ZoomPlanGrid {
    /// For a scale label.
    static let leastStep = 4

    let x: Int
    let width: Int
    let count: Int

    var step: Int { max(Self.leastStep, count > 0 ? width / count : width) }

    func column(_ rung: Int) -> Int { x + rung * step }
}
