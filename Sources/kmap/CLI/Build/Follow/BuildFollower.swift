import Foundation

struct BuildFollower {
    private static let pollNanoseconds: UInt64 = 250_000_000

    let pipeline: BuildPipeline

    func follow() async -> Int32 {
        var printer = LogPrinter()
        var news = StageNews()
        var gate = ProgressGate()
        while true {
            // Read in this order, so no line newer than the stages is printed.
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
            if CLIOutput.isJSON { reportProgress(of: snapshot, through: &gate) }
            if snapshot.finished { return BuildAnswer(snapshot: snapshot).give() }
            try? await Task.sleep(nanoseconds: Self.pollNanoseconds)
        }
    }

    private func reportProgress(of snapshot: BuildSnapshot, through gate: inout ProgressGate) {
        for stage in snapshot.stages where stage.status == .running {
            let id = stage.id.rawValue
            guard gate.speaks(stage: id, fraction: stage.fraction, overall: snapshot.overall, detail: stage.detail)
            else { continue }
            CLIOutput.progress(stage: id, fraction: stage.fraction, overall: snapshot.overall, detail: stage.detail)
        }
    }
}
