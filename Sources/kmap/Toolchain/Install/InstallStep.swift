import Foundation

protocol InstallStep: Sendable {
    var context: InstallContext { get }

    /// What a build under way may be running.
    var replaces: URL? { get }

    func run() async throws
}

extension InstallStep {
    var replaces: URL? { nil }

    var toolchain: Toolchain { context.toolchain }
    var log: Log { context.log }
    var runner: ProcessRunner { context.runner }
    var progress: InstallProgress? { context.progress }

    func begin(_ stage: String) {
        progress?.step(stage)
        log.step(stage)
    }

    /// All or none.
    func place(_ pairs: [(destination: URL, fresh: URL)]) throws {
        try ToolSwap.replace(pairs, sparing: context.sparingBuilds ? replaces : nil)
    }
}
