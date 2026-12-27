import Foundation

struct BurnPeaksCommand: CLICommand {
    let arguments: [String]

    static func pass(_ flags: CLIFlags, over tiles: URL, into out: URL) -> BurnPeaks {
        var burn = BurnPeaks(
            extracts: flags.values("pbf").map { URL(fileURLWithPath: $0) },
            tiles: BurnPeaks.tiles(in: tiles, to: out)
        )
        burn.threshold = flags.double("threshold")
        burn.radius = flags.double("radius") ?? burn.radius
        return burn
    }

    func run() -> Int32 {
        let flags = CLIFlags(arguments, valued: ["pbf", "hgt-dir", "out", "threshold", "radius"], switches: ["quiet"])
        // Every extract needs its own --pbf.
        if let refused = flags.refusal("burn-peaks", positionals: 0) {
            return refused
        }
        guard flags.has("pbf"), let source = flags.value("hgt-dir"), let out = flags.value("out") else {
            return CLIOutput.refuse(
                "usage: kmap burn-peaks --pbf <file>… --hgt-dir <dir> --out <dir>"
                    + " [--threshold M] [--radius M] [--quiet]"
            )
        }
        guard !URL(fileURLWithPath: out).sameFile(as: URL(fileURLWithPath: source)) else {
            return CLIOutput.refuse("burn-peaks: the output folder is the input folder — name another folder")
        }
        guard FileTools.isDirectory(URL(fileURLWithPath: source)) else {
            return CLIOutput.failure("folder not found: \(source)")
        }
        let bad = flags.notNumbers(["threshold", "radius"])
        guard bad.isEmpty else { return CLIOutput.refuse("--\(bad[0]) must be a number") }
        let burn = Self.pass(flags, over: URL(fileURLWithPath: source), into: URL(fileURLWithPath: out))
        guard burn.threshold ?? 0 >= 0, burn.radius > 0, burn.radius <= 10_000 else {
            return CLIOutput.refuse("--threshold must be 0 or more, and --radius above 0 and at most 10000 metres")
        }

        guard !burn.tiles.isEmpty else {
            return CLIOutput.failure("no .hgt files in \(source)")
        }
        return Interrupts.stopping { shouldStop in
            var burn = burn
            burn.shouldStop = shouldStop
            do {
                let report = try burn.run()
                if let trouble = report.troubles.first { throw trouble }
                BurnPeaksAnswer(report: report).give(quiet: flags.has("quiet"))
                return 0
            } catch is CancellationError {
                return CLIOutput.cancelled()
            } catch {
                return CLIOutput.failure("burn-peaks failed: \(ErrorWords.of(error))")
            }
        }
    }
}
