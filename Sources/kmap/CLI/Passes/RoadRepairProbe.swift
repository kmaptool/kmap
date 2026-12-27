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
            CLILog.line("routable ways: \(network.roadCount), points \(network.roadRefs.count)")
            CLILog.line("obstacles:     \(network.obstacleCount), points \(network.obstacleLat.count)")
            CLILog.line(String(format: "loaded in %.1f s", loadSeconds))

            let ((found, loose), scanSeconds) = timed { LooseEndSearch(network: network, limit: radius).candidates() }
            CLILog.line("road ends within \(radius) m of another line: \(found.count)")
            CLILog.line(String(format: "scanned in %.1f s", scanSeconds))

            let (onePlace, onePlaceSeconds) = timed {
                OnePlaceSearch(network: network, loose: loose, limit: radius).find()
            }
            CLILog.line("crossings with 2 nodes: \(onePlace.doubled.count)")
            CLILog.line("nodes on the line of another road: \(onePlace.touching.count)")
            CLILog.line("crossings without a common node: \(onePlace.allCrossings.count)")
            CLILog.line(String(format: "searched in %.2f s", onePlaceSeconds))

            let (plan, judgeSeconds) = timed {
                let hgt = CopernicusDEM.glo30.cacheDirectory
                let terrain = FileTools.exists(hgt) ? Terrain(directory: hgt) : nil
                return RepairPlanner(
                    network: network,
                    terrain: terrain,
                    bridging: true,
                    limit: radius,
                    onePlace: onePlace
                )
                .plan(found, loose: loose)
            }
            let inserts = plan.inserts.values.reduce(0) { $0 + $1.count }
            let extensions = plan.landings.count - plan.crossed
            for (verdict, count) in plan.verdicts { CLILog.line("  \(verdict): \(count)") }
            CLILog.line(
                "  moves \(plan.moves.count), merges \(plan.merges.count), "
                    + "inserts \(inserts), bridges \(plan.bridges.count), extensions \(extensions), "
                    + "crossings \(plan.crossed)"
            )
            CLILog.line(String(format: "judged in %.1f s", judgeSeconds))
            if let dump {
                do {
                    try FileTools.write(
                        plan.decisions.map { $0.line(in: network) }.sorted().joined(separator: "\n"),
                        to: dump
                    )
                } catch {
                    return CLIOutput.failure("cannot write \(dump.relativePath): \(ErrorWords.of(error))")
                }
            }
            CLIOutput.result([
                "routableWays": .int(network.roadCount),
                "routablePoints": .int(network.roadRefs.count),
                "obstacles": .int(network.obstacleCount),
                "obstaclePoints": .int(network.obstacleLat.count),
                "candidates": .int(found.count),
                "doubledCrossings": .int(onePlace.doubled.count),
                "nodesOnLines": .int(onePlace.touching.count),
                "openCrossings": .int(onePlace.allCrossings.count),
                "verdicts": .object(
                    Dictionary(plan.verdicts.map { ($0.verdict.description, $0.count) }, uniquingKeysWith: +)
                        .mapValues { .int($0) }
                ),
                "moves": .int(plan.moves.count),
                "merges": .int(plan.merges.count),
                "inserts": .int(inserts),
                "bridges": .int(plan.bridges.count),
                "extensions": .int(extensions),
                "crossings": .int(plan.crossed),
                "seconds": [
                    "load": .double(loadSeconds), "scan": .double(scanSeconds), "search": .double(onePlaceSeconds),
                    "judge": .double(judgeSeconds)
                ]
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
