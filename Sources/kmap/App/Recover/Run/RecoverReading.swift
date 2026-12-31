import Foundation

/// A reading of the look of a map by the cached OSM data.
struct RecoverReading: Sendable {
    let img: URL
    let log: Log
    let progress: RecoverProgress
    let runner: ProcessRunner
    /// Whether to read with any amount of data.
    let takesAnyGround: Bool

    func run() async throws -> RecoveryReport {
        // The rules of the last build may lack the features hidden from its map.
        let maker = StyleMaker(toolchain: Toolchain(settings: SettingsStore()))
        let rules = try await maker.neutralRules(log: log, runner: runner)
        defer { FileTools.removeIfPresent(rules) }
        return try await StyleRecovery(
            img: img,
            extracts: [],
            log: log,
            rulesDirectory: rules,
            progress: progress,
            anyGround: takesAnyGround,
            lookingForMore: !takesAnyGround
        ).run()
    }
}
