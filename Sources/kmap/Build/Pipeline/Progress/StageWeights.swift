import Foundation

/// Shares of a build's time, fitted to timed builds on macOS, Windows and Linux. The contours are
/// traced while the split runs and add little of their own.
struct StageWeights {
    static let measured = StageWeights(shares: [
        .preflight: 0.01, .dataUpdate: 0.01, .download: 0.23, .elevation: 0.20,
        .elevationBuild: 0.005, .split: 0.13, .compile: 0.395, .collect: 0.02
    ])

    let shares: [StageID: Double]

    subscript(stage: StageID) -> Double { shares[stage] ?? 0 }
}
