import Foundation

/// Reads an extract for all the annotations side by side.
struct AnnotateScans {
    private typealias Job = @Sendable (Idleness, ProgressReport) -> Void

    /// Of each scan on Germany.
    private static let barrierSeconds = 14.1, venueSeconds = 23.1

    let url: URL
    let repair: RepairScanOptions
    let marksVenues: Bool
    /// True while only the elevation is left to wait for, then false.
    let onHeld: (@Sendable (Bool) -> Void)?
    let shouldStop: @Sendable () -> Bool
    let timings = ScanTimings()

    init(
        of url: URL,
        repair: RepairScanOptions,
        marksVenues: Bool,
        onHeld: (@Sendable (Bool) -> Void)? = nil,
        shouldStop: @escaping @Sendable () -> Bool = { false }
    ) {
        self.url = url
        self.repair = repair
        self.marksVenues = marksVenues
        self.onHeld = onHeld
        self.shouldStop = shouldStop
    }

    /// Of the longest scan on Germany.
    static func seconds(repairing: Bool, markingVenues: Bool) -> Double {
        max(barrierSeconds, repairing ? RepairScan.seconds : 0, markingVenues ? venueSeconds : 0)
    }

    func run(progress: ProgressReport) throws -> AnnotateScanResults {
        // A lock per scan, so that none waits for another.
        let roads = Locked<Result<RepairScanResult, Error>>(.success(RepairScanResult()))
        let barriers = Locked<Result<BarrierTags, Error>>(.success(BarrierTags()))
        let venues = Locked<Result<VenueKeepers, Error>>(.success(VenueKeepers()))
        var jobs: [(what: String, run: Job)] = []
        if repair.isOn {
            jobs.append(
                (
                    "repairing road ends",
                    { idleness, report in
                        let scan = RepairScan(
                            url: url,
                            options: repair,
                            timings: timings,
                            idleness: idleness,
                            shouldStop: shouldStop,
                            progress: report
                        )
                        let result = Result { try scan.run() }
                        roads.withLock { $0 = result }
                    }
                )
            )
        }
        jobs.append(
            (
                "classifying barriers",
                { _, report in
                    let result = Result { try BarrierScan(url: url, shouldStop: shouldStop, progress: report).tags() }
                    barriers.withLock { $0 = result }
                }
            )
        )
        if marksVenues {
            jobs.append(
                (
                    "finding repeated venues",
                    { _, report in
                        let result = Result {
                            try VenueScan(url: url, shouldStop: shouldStop, progress: report).keepers()
                        }
                        venues.withLock { $0 = result }
                    }
                )
            )
        }

        let idleness = Idleness(jobs: jobs.count) { [onHeld] in onHeld?($0) }
        let reported = ParallelProgress(slowestOf: jobs.count, into: progress)
        let scans = DispatchGroup()
        for (lane, job) in jobs.enumerated() {
            DispatchQueue.global(qos: .userInitiated).async(group: scans) {
                defer { idleness.finished() }
                timings.timed(job.what) { job.run(idleness, reported.piece(lane)) }
            }
        }
        scans.wait()
        if shouldStop() { throw CancellationError() }
        // In a fixed order, whichever scan failed first.
        return AnnotateScanResults(
            repair: try roads.withLock { $0 }.get(),
            barriers: try barriers.withLock { $0 }.get(),
            venues: try venues.withLock { $0 }.get()
        )
    }
}
