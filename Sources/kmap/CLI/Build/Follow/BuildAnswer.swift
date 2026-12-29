import Foundation

struct BuildAnswer {
    let snapshot: BuildSnapshot

    private var stages: JSONValue {
        .array(
            snapshot.stages.map { stage in
                [
                    "id": .string(stage.id.rawValue),
                    "title": .string(stage.id.title),
                    "status": .string(stage.status.rawValue),
                    "seconds": .double(stage.seconds),
                    "peakBytes": .int(Int(stage.peakBytes))
                ]
            }
        )
    }

    func give() -> Int32 {
        if let failure = snapshot.failure { return failed(failure) }
        if snapshot.cancelled { return CLIOutput.cancelled() }
        guard let destination = snapshot.outputs.first?.url.deletingLastPathComponent() else {
            return failed("no output")
        }
        CLILog.line("")
        for output in snapshot.outputs {
            CLILog.line("\(output.name)  \(Fmt.bytes(output.size))")
        }
        CLILog.line(PathText.display(destination))
        // The last progress event has the final share.
        CLIOutput.progress(stage: nil, fraction: nil, overall: snapshot.overall)
        CLIOutput.result([
            "destination": .string(destination.path),
            "outputs": .array(
                snapshot.outputs.map {
                    ["name": .string($0.name), "path": .string($0.url.path), "bytes": .int(Int($0.size))]
                }
            ),
            "stages": stages,
            "seconds": .double((snapshot.finishedAt ?? Date()).timeIntervalSince(snapshot.startedAt))
        ])
        return 0
    }

    private func failed(_ why: String) -> Int32 {
        CLILog.error("")
        return CLIOutput.failure("failed: \(why)")
    }
}
