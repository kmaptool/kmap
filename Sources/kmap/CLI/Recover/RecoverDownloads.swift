import Foundation

enum RecoverDownloads {
    static func downloadRegion(for img: URL, log: Log) async throws -> Bool {
        let index = RegionIndex()
        try await index.load()
        let next = await GroundChoice(drawn: DrawnGround(of: img), index: index).next(asking: false)
        for pick in next.picks {
            // Said before it starts: an extract can take minutes.
            let size = pick.size.map { ", \(Fmt.bytes($0))" } ?? ""
            CLILog.line("downloading \(pick.region.id)\(size), the ground recover reads")
            try await fetch(pick.region, log: log)
        }
        return !next.picks.isEmpty
    }

    static func groundWorthReading(after report: RecoveryReport) -> (region: Region, codes: Int)? {
        guard report.remainder != nil, let index = RegionIndex.kept() else { return nil }
        return GroundChoice.worth(after: report, index: index)
    }

    static func adviseMore(_ best: (region: Region, codes: Int)) async {
        let size = await RegionFetch.size(of: best.region).map { ", \(Fmt.bytes($0))" } ?? ""
        CLILog.line(
            "\n\(best.region.id) may settle \(best.codes) of the codes not settled:"
                + " --more downloads it\(size) and reads the map again"
        )
    }

    static func readMore(after report: RecoveryReport, log: Log) async throws -> Bool {
        guard let left = report.remainder, left.unsettled > 0 else { return false }
        let index = RegionIndex()
        try await index.load()
        guard let best = GroundChoice.best(after: report, index: index) else {
            CLILog.line("no region left to download may settle any of the codes not settled")
            return false
        }
        guard left.isWorth(best.codes) else {
            CLILog.line(
                "the region that may settle the most of the codes not settled, \(best.region.id),"
                    + " may settle \(best.codes): too few to read it for"
            )
            return false
        }
        let size = await RegionFetch.size(of: best.region).map { ", \(Fmt.bytes($0))" } ?? ""
        CLILog.line(
            "\(best.region.id) may settle \(best.codes) of the codes not settled:"
                + " downloading it\(size) and reading the map again"
        )
        try await fetch(best.region, log: log)
        return true
    }

    private static func fetch(_ region: Region, log: Log) async throws {
        let fetched = try await RegionFetch(
            downloader: Downloader(log: log),
            connections: SettingsStore().settings.downloadConnections
        ).fetch([region])
        guard fetched else { throw CancellationError() }
    }
}
