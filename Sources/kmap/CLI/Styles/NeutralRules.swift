import Foundation

/// kmap's rules without the choices of any build.
enum NeutralRules {
    static func unpacked(log: Log) async throws -> URL {
        let settings = CLISettings.store()
        let toolchain = Toolchain(settings: settings)
        return try await StyleMaker(toolchain: toolchain).neutralRules(log: log, runner: ProcessRunner())
    }
}
