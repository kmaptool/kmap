import Foundation

/// Reads the look of a map in the background and downloads the missing OSM data.
@MainActor
final class RecoverSession {
    let img: URL
    let log = Log()
    let progress = RecoverProgress()
    var phase: RecoverPhase = .intro
    private(set) var startedAt = Date()
    /// Of the last complete reading, also after a later one fails.
    var report: RecoveryReport?
    private(set) var failure: String?
    /// The regions to download, while the question is open.
    var offering: Question<[Region]>?
    private(set) var downloader: Downloader?
    /// The region being downloaded.
    private(set) var fetching = ""

    private var work: Task<Void, Never>?
    private var runner: ProcessRunner?
    private var takesAnyGround = false

    init(img: URL) {
        self.img = img
    }

    var isActive: Bool { phase == .running || phase == .downloading }

    var hasStyle: Bool { report?.style.isEmpty == false }

    func start(_ ctx: AppContext) {
        phase = .running
        startedAt = Date()
        failure = nil
        progress.move(to: .preparing)
        let runner = ProcessRunner()
        self.runner = runner
        let img = img, log = log
        let reading = RecoverReading(
            img: img,
            log: log,
            progress: progress,
            runner: runner,
            takesAnyGround: takesAnyGround
        )
        let ground = RecoverGround(img: img, index: ctx.regions.index), before = report?.remainder
        perform { [self] in
            do {
                let report = try await reading.run()
                await end(with: report, more: ground.more(after: report, since: before))
            } catch let trouble as RecoveryTrouble where !Task.isCancelled {
                if case .noExtracts(let frame) = trouble {
                    try await end(with: ground.missing(over: frame, isShort: false), ctx)
                } else if trouble.isTooLittleGround {
                    log.warn("\(trouble)")
                    try await end(with: ground.missing(over: MapFrame.of(img), isShort: true), ctx)
                } else if let file = trouble.damagedExtract, SuspectExtract.putAsideDamaged(file) {
                    log.warn("\(trouble)")
                    await start(ctx)
                } else {
                    throw trouble
                }
            }
        }
    }

    func download(_ regions: [Region], _ ctx: AppContext) {
        phase = .downloading
        startedAt = Date()
        fetching = ""
        let downloader = Downloader(log: log)
        self.downloader = downloader
        // As many connections as in a build, so that the parts of a broken download fit.
        let connections = ctx.settings.settings.downloadConnections
        perform { [self] in
            let fetch = RegionFetch(downloader: downloader, connections: connections)
            let isComplete = try await fetch.fetch(regions) { region in await self.show(region) }
            if isComplete { await start(ctx) } else { await stop() }
        }
    }

    func decline() {
        offering = nil
        failure = nil
        stop()
    }

    func cancel() {
        downloader?.cancel()
        runner?.cancel()
        work?.cancel()
    }

    /// Shown beside the report, if any.
    func fail(_ trouble: String) {
        failure = trouble
        phase = report == nil ? .failed : .done
    }

    private func stop() { phase = report == nil ? .cancelled : .done }

    private func show(_ region: Region) { fetching = region.name }

    // MARK: The work

    private func perform(_ body: @escaping @Sendable () async throws -> Void) {
        // The previous work may be cancelled as it ends.
        guard work?.isCancelled != true else { return stop() }
        work = Task.detached(priority: .userInitiated) { [weak self] in
            do { try await body() } catch { await self?.end(with: error) }
        }
    }

    private func end(with error: Error) {
        // A cancelled request ends with an error of its own.
        if error is CancellationError || work?.isCancelled == true {
            stop()
        } else {
            fail(RecoverFailureWords.of(error))
        }
    }

    private func end(with report: RecoveryReport, more: (region: Region, codes: Int, size: Int64?)?) {
        self.report = report
        phase = .done
        guard let more, let remainder = report.remainder, work?.isCancelled != true else { return }
        offering = RecoverQuestions.moreGround(more.region, size: more.size, settling: more.codes, of: remainder)
    }

    private func end(with answer: RecoverGroundAnswer, _ ctx: AppContext) {
        guard work?.isCancelled != true else { return stop() }
        switch answer {
        case .download(let picks): offering = RecoverQuestions.download(picks)
        case .takeAny:
            takesAnyGround = true
            start(ctx)
        case .none(let reason): fail(reason)
        }
    }
}
