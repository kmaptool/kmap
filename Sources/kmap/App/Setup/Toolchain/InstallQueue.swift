/// 2 installs that overlap are not run at once.
@MainActor
final class InstallQueue {
    private(set) var running: [ToolID: InstallJob] = [:]
    private(set) var waiting: [ToolID] = []

    var isBusy: Bool { !running.isEmpty || !waiting.isEmpty }

    func isInstalling(_ id: ToolID) -> Bool { running[id] != nil || isWaiting(id) }

    func isWaiting(_ id: ToolID) -> Bool { waiting.contains(id) }

    /// Those running, and those queued before `id`.
    func blockers(of id: ToolID) -> [ToolID] {
        blockers(of: id, ahead: waiting.prefix { $0 != id })
    }

    /// Returns false if `id` was queued instead.
    func admit(_ id: ToolID) -> Bool {
        guard blockers(of: id).isEmpty else {
            waiting.append(id)
            return false
        }
        return true
    }

    func begin(_ id: ToolID) -> InstallJob {
        let job = InstallJob()
        running[id] = job
        return job
    }

    func finish(_ id: ToolID) { running.removeValue(forKey: id) }

    func takeReady() -> ToolID? {
        guard let at = waiting.indices.first(where: { blockers(of: waiting[$0], ahead: waiting.prefix($0)).isEmpty })
        else { return nil }
        return waiting.remove(at: at)
    }

    func stopAll() {
        for job in running.values { job.stop() }
        waiting.removeAll()
    }

    private func blockers(of id: ToolID, ahead: ArraySlice<ToolID>) -> [ToolID] {
        (running.keys.sorted { $0.rawValue < $1.rawValue } + ahead).filter { id.overlaps($0) }
    }
}
