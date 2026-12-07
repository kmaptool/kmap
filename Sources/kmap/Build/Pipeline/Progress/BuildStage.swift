import Foundation

struct BuildStage {
    let id: StageID
    var status: StageStatus = .pending
    var detail: String = ""
    /// Nil shows a spinner.
    var fraction: Double? = nil
    /// Lanes waiting on another stage, and those at work. 0 lanes count as 1.
    var waiters = 0
    var lanes = 0

    var startedAt: Date?
    var seconds: Double = 0
    var peakBytes: Int64 = 0

    /// 1 region waiting while another scans is work.
    var isWaiting: Bool { status == .running && waiters > 0 && waiters >= max(1, lanes) }

    /// It runs unseen: waiting, or the split reading ahead of the elevation.
    func isHeld(among stages: [BuildStage]) -> Bool {
        guard status == .running else { return false }
        if isWaiting { return true }
        return id == .split && stages.contains { $0.id == .elevation && $0.status == .running }
    }

    /// Never backwards: each piece of work counts from its own start.
    mutating func advance(to position: Double) {
        fraction = max(fraction ?? 0, min(1, position))
    }
}
