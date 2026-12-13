import Foundation

struct ContoursCommand: CLICommand {
    private static let defaultStepMetres = 20
    private static let majorEverySteps = 10
    private static let mediumEverySteps = 5
    private static let valued: Set<String> = [
        "step", "clip", "flatness", "dump-paths", "out", "major", "medium", "start-node-id", "start-way-id"
    ]
    private static let switches: Set<String> = ["raw", "no-split", "deviation", "collinear", "lengths", "per-level"]

    let arguments: [String]

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: Self.valued, switches: Self.switches)
        if let refused = flags.refusal("contours", positionals: 1) {
            return refused
        }
        guard let path = flags.positionals.first else {
            return CLIOutput.refuse(
                "usage: kmap contours <tile.hgt> [--step \(Self.defaultStepMetres)] [--out <file.pbf>]"
                    + " [--clip S,W,N,E] [--major M] [--medium M] [--start-node-id N] [--start-way-id N]"
                    + " [--raw] [--no-split] [--flatness D] [--dump-paths F] [--deviation] [--collinear]"
                    + " [--lengths] [--per-level]"
            )
        }
        let step = flags.int("step") ?? Self.defaultStepMetres
        guard flags.notWholeNumbers(["step"]).isEmpty, (1...10_000).contains(step) else {
            return CLIOutput.refuse("--step must be a whole number of metres from 1 to 10000")
        }
        guard flags.notNumbers(["flatness"]).isEmpty, (flags.double("flatness") ?? 0) >= 0 else {
            return CLIOutput.refuse("--flatness must be a number, 0 or more")
        }
        let whole = ["major", "medium", "start-node-id", "start-way-id"]
        if let bad = whole.first(where: { flags.has($0) && (flags.int($0) ?? -1) < 0 }) {
            return CLIOutput.refuse("--\(bad) must be a whole number, 0 or more")
        }
        let clip = flags.value("clip").map(BoxArgument.of)
        if clip == .some(nil) {
            return CLIOutput.refuse("--clip must be a box in degrees: S,W,N,E with S < N and W < E")
        }
        let tile = URL(fileURLWithPath: path)
        let out = flags.value("out").map { URL(fileURLWithPath: $0) }
        let paths = flags.value("dump-paths").map { URL(fileURLWithPath: $0) }
        if let refusal = OverwriteCheck.refusal("contours", writing: [out, paths], reading: [tile]) {
            return CLIOutput.refuse(refusal)
        }
        guard FileTools.exists(tile) else { return CLIOutput.failure("file not found: \(path)") }
        do {
            let started = Date()
            let grid = try Contours.Grid(contentsOf: tile)
            var tracer = Contours(grid: grid, step: step)
            // Over 180 deg the far side of the box is a whole turn from the tiles there.
            if let clip = (clip ?? nil)?.turned(toward: grid.longitude(Double(grid.n - 1) / 2)) {
                tracer.clip = (minLat: clip.minLat, minLon: clip.minLon, maxLat: clip.maxLat, maxLon: clip.maxLon)
            }
            tracer.tidy = !flags.has("raw")
            if let flatness = flags.double("flatness") { tracer.flatness = flatness }
            let traced = tracer.trace()
            let lines = flags.has("no-split") ? traced : Contours.split(traced)
            let seconds = Date().timeIntervalSince(started)
            let census = ContourCensus(of: lines)
            CLILog.line(census.line)
            CLILog.line(String(format: "traced in %.1f s", seconds))
            let diagnostics = ContourDiagnostics(lines: lines, grid: grid, step: step, flatness: tracer.flatness)
            if let paths { try diagnostics.dumpPaths(to: paths) }
            let measured = try report(diagnostics, writing: out, flags: flags)
            // Last: a run that could not write its files has no result.
            CLIOutput.result(census.asData(step: step, seconds: seconds, measured: measured))
            return 0
        } catch is CancellationError {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure("contours failed: \(ErrorWords.of(error))")
        }
    }

    private func report(
        _ diagnostics: ContourDiagnostics,
        writing out: URL?,
        flags: CLIFlags
    ) throws -> [String: JSONValue] {
        var measured: [String: JSONValue] = [:]
        if flags.has("deviation") { measured["deviationDegrees"] = diagnostics.reportDeviation() }
        if let out { try write(diagnostics.lines, to: out, step: diagnostics.step, flags: flags) }
        if flags.has("collinear") { measured["collinearity"] = diagnostics.reportCollinearity() }
        if flags.has("lengths") { measured["lengths"] = diagnostics.reportLengths() }
        if flags.has("per-level") { measured["perLevel"] = diagnostics.reportPerLevel() }
        return measured
    }

    private func write(_ lines: [Contours.Line], to out: URL, step: Int, flags: CLIFlags) throws {
        let counts = try Interrupts.stopping { shouldStop in
            try ContourOutput.write(
                lines,
                to: out,
                nodeStart: flags.int("start-node-id").map(Int64.init) ?? ContourOutput.nodeIDBase,
                wayStart: flags.int("start-way-id").map(Int64.init) ?? ContourOutput.wayIDBase,
                major: flags.int("major") ?? step * Self.majorEverySteps,
                medium: flags.int("medium") ?? step * Self.mediumEverySteps,
                shouldStop: shouldStop
            )
        }
        CLILog.line("wrote \(counts.nodes) node(s) and \(counts.ways) way(s)")
    }
}
