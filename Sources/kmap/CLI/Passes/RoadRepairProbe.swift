import Foundation

/// The road repair rehearsed on an extract, each step timed.
struct RoadRepairProbe {
    let extract: URL
    let dump: URL?

    func run() -> Int32 {
        let radius = BuildRecipe.defaultHealRadius
        do {
            let (network, loadSeconds) = try timed {
                try RoadNetworkLoader(url: extract).load()
            }
            CLILog.line("routable ways: \(network.wayCount), points \(network.refs.count)")
            CLILog.line("obstacles:     \(network.obstacleCount), points \(network.obstacleLat.count)")
            CLILog.line(String(format: "loaded in %.1f s", loadSeconds))

            let ((found, loose), scanSeconds) = timed { RoadRepair(network: network, limit: radius).candidates() }
            CLILog.line("road ends within \(radius) m of another line: \(found.count)")
            CLILog.line(String(format: "scanned in %.1f s", scanSeconds))

            let (plan, judgeSeconds) = timed {
                let hgt = CopernicusDEM.glo30.cacheDirectory
                let terrain = FileTools.exists(hgt) ? Terrain(directory: hgt) : nil
                return RepairPlanner(network: network, terrain: terrain, bridging: true, limit: radius)
                    .plan(found, loose: loose)
            }
            let inserts = plan.inserts.values.reduce(0) { $0 + $1.count }
            for (reason, count) in plan.counts.sorted(by: { ($0.value, $1.key) > ($1.value, $0.key) }) {
                CLILog.line("  \(reason): \(count)")
            }
            CLILog.line(
                "  moves \(plan.moves.count), merges \(plan.merges.count), "
                    + "inserts \(inserts), bridges \(plan.bridges.count), extensions \(plan.extensions.count)"
            )
            CLILog.line(String(format: "judged in %.1f s", judgeSeconds))
            if let dump {
                do {
                    try FileTools.write(plan.trace.sorted().joined(separator: "\n"), to: dump)
                } catch {
                    return CLIOutput.failure("cannot write \(dump.relativePath): \(ErrorWords.of(error))")
                }
            }
            CLIOutput.result([
                "routableWays": .int(network.wayCount),
                "routablePoints": .int(network.refs.count),
                "obstacles": .int(network.obstacleCount),
                "obstaclePoints": .int(network.obstacleLat.count),
                "candidates": .int(found.count),
                "verdicts": .object(plan.counts.mapValues { .int($0) }),
                "moves": .int(plan.moves.count),
                "merges": .int(plan.merges.count),
                "inserts": .int(inserts),
                "bridges": .int(plan.bridges.count),
                "extensions": .int(plan.extensions.count),
                "seconds": ["load": .double(loadSeconds), "scan": .double(scanSeconds), "judge": .double(judgeSeconds)]
            ])
            return 0
        } catch {
            return CLIOutput.failure("cannot read \(extract.relativePath): \(ErrorWords.of(error))")
        }
    }

    private func timed<T>(_ work: () throws -> T) rethrows -> (T, seconds: Double) {
        let started = Date()
        let made = try work()
        return (made, Date().timeIntervalSince(started))
    }
}
