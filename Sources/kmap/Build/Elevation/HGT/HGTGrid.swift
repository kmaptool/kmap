import Foundation

/// The grid of a .hgt tile. Both edges of the degree are on it.
struct HGTGrid: Equatable, Sendable {
    static let arcSecondsPerDegree = 3600
    static let oneArcSecond = HGTGrid(step: 1)
    static let threeArcSeconds = HGTGrid(step: 3)

    /// Arc-seconds between the samples.
    let step: Int

    /// - Precondition: `step` divides a degree.
    init(step: Int) {
        precondition(Self.arcSecondsPerDegree % step == 0)
        self.step = step
    }

    init?(bytes: Int) {
        guard let grid = [Self.oneArcSecond, .threeArcSeconds].first(where: { $0.bytes == bytes }) else { return nil }
        self = grid
    }

    /// Samples per side.
    var side: Int { Self.arcSecondsPerDegree / step + 1 }
    var bytes: Int { side * side * 2 }

    /// Whether the file, or the one it links to, has every sample.
    func isWhole(_ file: URL) -> Bool { FileTools.size(of: file) == Int64(bytes) }
}
