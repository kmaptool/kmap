import Foundation

/// Prepares an extract for mkgmap: tags the barriers with the kind of their way, drops repeated
/// descriptions, marks repeated venues and repairs road ends.
struct AnnotatePass: Sendable {
    private enum Step: Hashable, Sendable {
        case scans, rewrite
    }

    /// On Germany.
    private static let rewriteSeconds = 22.9

    var source: URL
    var destination: URL
    var repair = RepairScanOptions()
    /// Of the names of the repair links.
    var language = "en"
    var labels = LabelRules()
    var markDuplicateVenues = false
    /// Added to the output, as splitter cuts the contours of another file at the tiles.
    var contours: [URL] = []
    /// True when only the elevation is left to wait for, false after the wait.
    var onHeld: (@Sendable (Bool) -> Void)?
    /// True ends the pass. The cancellation of a task is not seen on other threads.
    var shouldStop: @Sendable () -> Bool = { false }
    var progress = ProgressReport.silent

    private var course: ProgressCourse<Step> {
        ProgressCourse([
            (.scans, AnnotateScans.seconds(repairing: repair.isOn, markingVenues: markDuplicateVenues)),
            (.rewrite, Self.rewriteSeconds)
        ])
    }

    static func seconds(repairing: Bool, markingVenues: Bool) -> Double {
        AnnotateScans.seconds(repairing: repairing, markingVenues: markingVenues) + rewriteSeconds
    }

    @discardableResult
    func run(log: (String) -> Void) throws -> RewriteTally { try write(try scan(log: log), log: log) }

    /// What there is to change. Reads the whole extract.
    func scan(log: (String) -> Void) throws -> AnnotateScanResults {
        // Before the long read.
        try RewriteTrouble.refuseOverwriting(source, contours, with: destination)
        let started = Date()
        let scans = AnnotateScans(
            of: source,
            repair: repair,
            marksVenues: markDuplicateVenues,
            onHeld: onHeld,
            shouldStop: shouldStop
        )
        let scanned = try scans.run(progress: progress.part(.scans, of: course))
        if let line = Measured.line("scanned the extract", since: started) { log(line) }
        if Measured.reported {
            for (what, seconds) in scans.timings.slowestFirst { log(String(format: "    %@ %.1f s", what, seconds)) }
        }
        if repair.isOn { AnnotateReport(scanned: scanned, radius: repair.radius).repairLines.forEach(log) }
        return scanned
    }

    func write(_ scanned: AnnotateScanResults, log: (String) -> Void) throws -> RewriteTally {
        let started = Date()
        var rewriter = rewriter(for: scanned)
        rewriter.progress = progress.part(.rewrite, of: course)
        let tally = try rewriter.write(to: destination)
        if let line = Measured.line("wrote the extract", since: started) { log(line) }
        AnnotateReport(scanned: scanned, radius: repair.radius)
            .lines(of: tally, contourFiles: contours.count).forEach(log)
        return tally
    }

    private func rewriter(for scanned: AnnotateScanResults) -> PBFRewriter {
        var rewriter = PBFRewriter(
            url: source,
            plan: scanned.repair.plan,
            language: language
        )
        rewriter.barriers = scanned.barriers.kinds
        rewriter.ferrataEnds = scanned.barriers.ferratas.routeEnds(after: scanned.repair.plan.merges)
        rewriter.venues = scanned.venues
        rewriter.labels = labels
        rewriter.contours = contours
        rewriter.shouldStop = shouldStop
        return rewriter
    }
}
