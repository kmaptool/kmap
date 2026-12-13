import Foundation

enum RecoverDownloads {
    static func downloadRegion(for img: URL, log: Log) async throws -> Bool {
        let index = RegionIndex()
        try await index.load()
        let next = await GroundChoice(drawn: DrawnGround(of: img), index: index).next(asking: false)
        for pick in next.picks {
            // Printed first: the download can take minutes.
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
        let size = await RegionFetch.size(of: best.region).map { " (\(Fmt.bytes($0)))" } ?? ""
        CLILog.line(
            "\n\(best.region.id) may determine \(best.codes) of the undetermined codes:"
                + " with --more it is downloaded\(size) and the map is read again"
        )
    }

    static func readMore(after report: RecoveryReport, log: Log) async throws -> Bool {
        guard let left = report.remainder, left.unsettled > 0 else { return false }
        let index = RegionIndex()
        try await index.load()
        guard let best = GroundChoice.best(after: report, index: index) else {
            CLILog.line("no region left to download may determine any of the undetermined codes")
            return false
        }
        guard left.isWorth(best.codes) else {
            CLILog.line(
                "\(best.region.id) may determine \(best.codes) of the undetermined codes, more than any other"
                    + " region: too few, the region is not read"
            )
            return false
        }
        let size = await RegionFetch.size(of: best.region).map { " (\(Fmt.bytes($0)))" } ?? ""
        CLILog.line(
            "\(best.region.id) may determine \(best.codes) of the undetermined codes:"
                + " downloading it\(size) and reading the map again"
        )
        try await fetch(best.region, log: log)
        return true
    }

    private static func fetch(_ region: Region, log: Log) async throws {
        let fetched = try await RegionFetch(
            downloader: Downloader(log: log),
            connections: CLISettings.store().settings.downloadConnections
        ).fetch([region])
        guard fetched else { throw CancellationError() }
    }
}
