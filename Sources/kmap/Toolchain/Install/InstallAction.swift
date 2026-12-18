typealias InstallAction = (
    _ id: ToolID, _ log: Log, _ runner: ProcessRunner,
    _ progress: InstallProgress
) async throws -> Void
