import Foundation

struct StageNews {
    private var lastReported: [String: StageStatus] = [:]
    /// A stage that began and ended between 2 polls is never seen running.
    private var headed = Set<String>()
    private var lastSeen: [String: StageStatus] = [:]
    private var lastPoll = Date.distantPast

    /// A stage reported running is not pending again; in a stopped build it ends `failed`.
    static func reported(_ status: StageStatus, after last: StageStatus?, ended: Bool) -> StageStatus? {
        guard let last else { return status }
        guard status != last else { return nil }
        if status == .pending { return ended && last == .running ? .failed : nil }
        return status
    }

    static func heads(_ status: StageStatus, seen last: StageStatus?, before: Bool, ran: Bool = false) -> Bool {
        let ended = status == .done || status == .failed || (status == .skipped && ran)
        guard status == .running || ended else { return false }
        return !before || (status == .running && last != .running)
    }

    mutating func marks(
        _ stages: [BuildStage],
        ended: Bool,
        stopped: String,
        polled: Date
    ) -> [(at: Date, mark: LogPrinterItem)] {
        var marks: [(at: Date, mark: LogPrinterItem)] = []
        for stage in stages {
            let id = stage.id.rawValue
            let heading = Self.heads(
                stage.status,
                seen: lastSeen[id],
                before: headed.contains(id),
                ran: stage.startedAt != nil
            )
            let status = Self.reported(stage.status, after: lastReported[id], ended: ended)
            let began = max(stage.startedAt ?? lastPoll, lastPoll)
            var at = began
            if [.done, .failed, .skipped].contains(stage.status), let started = stage.startedAt {
                at = max(started.addingTimeInterval(stage.seconds), lastPoll)
            }
            lastSeen[id] = stage.status
            if heading {
                headed.insert(id)
                marks.append((began, .heading("── \(stage.id.title)")))
            }
            if let status {
                // Running is reported before the end.
                if status == .done || status == .failed || status == .skipped, lastReported[id] != .running,
                    let started = stage.startedAt
                {
                    marks.append((max(started, lastPoll), .stage(stage.id, .running, detail: "")))
                }
                lastReported[id] = status
                marks.append((at, .stage(stage.id, status, detail: status == stage.status ? stage.detail : stopped)))
            }
        }
        lastPoll = polled
        return marks
    }
}
