import Foundation

struct InstallContext: Sendable {
    let toolchain: Toolchain
    let log: Log
    let runner: ProcessRunner
    var progress: InstallProgress?
    /// Replace nothing a build runs. Off for a renewal, which holds the tools itself.
    var sparingBuilds = true

    @discardableResult
    func unpacker(_ format: ArchiveFormat = .zip) throws -> Archive {
        guard let archive = Archive.found(format) else { throw InstallError(Archive.missingNote(format)) }
        return archive
    }

    func unpack(_ file: URL, into folder: URL, format: ArchiveFormat = .zip) async throws {
        let unpack = try unpacker(format).unpack(file, into: folder)
        try await runner.run(unpack.executable, unpack.arguments) { log.output($0) }
    }
}
