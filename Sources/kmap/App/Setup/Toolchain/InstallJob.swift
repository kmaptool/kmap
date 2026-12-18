final class InstallJob {
    let progress = InstallProgress()
    let runner = ProcessRunner()
    var task: Task<Void, Never>?

    /// A download ends with the task, a tool with the runner.
    func stop() {
        task?.cancel()
        runner.cancel()
    }
}
