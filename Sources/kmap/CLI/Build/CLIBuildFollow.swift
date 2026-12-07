import Foundation

extension CLI {
    struct StageNews {
        private var lastReported: [String: StageStatus] = [:]
        /// One that began and ended between 2 polls is never seen running.
        private var headed = Set<String>()
        private var lastSeen: [String: StageStatus] = [:]
        private var lastPoll = Date.distantPast

        mutating func marks(
            _ stages: [BuildStage],
            ended: Bool,
            stopped: String,
            polled: Date
        ) -> [(at: Date, mark: LogPrinter.Item)] {
            var marks: [(at: Date, mark: LogPrinter.Item)] = []
            for stage in stages {
                let id = stage.id.rawValue
                let heading = heads(
                    stage.status,
                    seen: lastSeen[id],
                    before: headed.contains(id),
                    ran: stage.startedAt != nil
                )
                let status = reported(stage.status, after: lastReported[id], ended: ended)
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
                    // So a stream reader never sees a stage skip a step.
                    if status == .done || status == .failed || status == .skipped, lastReported[id] != .running,
                        let started = stage.startedAt
                    {
                        marks.append((max(started, lastPoll), .stage(stage.id, .running, detail: "")))
                    }
                    lastReported[id] = status
                    marks.append(
                        (at, .stage(stage.id, status, detail: status == stage.status ? stage.detail : stopped))
                    )
                }
            }
            lastPoll = polled
            return marks
        }
    }

    private static let followPollNanoseconds: UInt64 = 250_000_000

    /// Never back to not started for a stage a reader saw at work. One held by a stopped build
    /// ends `failed`.
    static func reported(
        _ status: StageStatus,
        after last: StageStatus?,
        ended: Bool
    ) -> StageStatus? {
        guard let last else { return status }
        guard status != last else { return nil }
        if status == .pending { return ended && last == .running ? .failed : nil }
        return status
    }

    static func heads(
        _ status: StageStatus,
        seen last: StageStatus?,
        before: Bool,
        ran: Bool = false
    ) -> Bool {
        let ended = status == .done || status == .failed || (status == .skipped && ran)
        guard status == .running || ended else { return false }
        return !before || (status == .running && last != .running)
    }

    static func follow(_ pipeline: BuildPipeline) async -> Int32 {
        var printer = LogPrinter()
        var news = StageNews()
        var gate = ProgressGate()
        while true {
            // The count before the stages, the lines after: a line printed now was written before
            // this look.
            let polled = Date()
            let last = pipeline.log.lastSeq
            let snapshot = pipeline.snapshot()
            let lines = pipeline.log.snapshot()
            let marks = news.marks(
                snapshot.stages,
                ended: snapshot.finished,
                stopped: snapshot.cancelled ? t("cancelled") : t("failed"),
                polled: polled
            )
            printer.drain(lines, marks: marks, through: snapshot.finished ? .max : last)

            if CLIOutput.isJSON {
                for stage in snapshot.stages where stage.status == .running {
                    guard
                        gate.speaks(
                            stage: stage.id.rawValue,
                            fraction: stage.fraction,
                            overall: snapshot.overall,
                            detail: stage.detail
                        )
                    else { continue }
                    CLIOutput.progress(
                        stage: stage.id.rawValue,
                        fraction: stage.fraction,
                        overall: snapshot.overall,
                        detail: stage.detail
                    )
                }
            }

            if snapshot.finished { return finished(snapshot) }
            try? await Task.sleep(nanoseconds: followPollNanoseconds)
        }
    }

    private static func finished(_ snapshot: BuildSnapshot) -> Int32 {
        if let failure = snapshot.failure {
            return CLIOutput.failure("\nfailed: \(failure)")
        }
        if snapshot.cancelled { return CLIOutput.cancelled() }
        // An earlier build may have the folder without a number.
        guard let destination = snapshot.outputs.first?.url.deletingLastPathComponent() else {
            return CLIOutput.failure("\nfailed: no output")
        }
        CLILog.line("")
        for output in snapshot.outputs {
            CLILog.line("\(output.name)  \(Fmt.bytes(output.size))")
        }
        CLILog.line(Paths.display(destination))
        // So a parser need not special-case the result.
        CLIOutput.progress(stage: nil, fraction: nil, overall: snapshot.overall)
        CLIOutput.result([
            "destination": .string(destination.path),
            "outputs": .array(
                snapshot.outputs.map {
                    [
                        "name": .string($0.name), "path": .string($0.url.path),
                        "bytes": .int(Int($0.size))
                    ]
                }
            ),
            "stages": .array(
                snapshot.stages.map { stage in
                    [
                        "id": .string(stage.id.rawValue),
                        "title": .string(stage.id.title),
                        "status": .string(stage.status.rawValue),
                        "seconds": .double(stage.seconds),
                        "peakBytes": .int(Int(stage.peakBytes))
                    ]
                }
            ),
            "seconds": .double((snapshot.finishedAt ?? Date()).timeIntervalSince(snapshot.startedAt))
        ])
        return 0
    }
}
