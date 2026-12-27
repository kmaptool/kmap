import Foundation

final class RecoverScreen: Screen {
    let img: URL
    let typ: URL
    var phase: RecoverPhase = .intro
    let log = Log()
    let progress = RecoverProgress()
    var work: Task<Void, Never>?
    var startedAt = Date()
    var report: RecoveryReport?
    var failure: String?
    var saved = false

    private(set) var messageIsError = false
    var offering: Question<[Region]>?
    /// True once no more ground can be had: the run takes what there is.
    var anyGround = false
    var asking: Question<Route>?
    var downloader: Downloader?
    private var runner: ProcessRunner?
    var fetching = ""
    var message: String? { didSet { messageIsError = false } }

    init(img: URL, typ: URL) {
        self.img = img
        self.typ = typ
    }

    var page: Page { Page(t("recover the style"), keys: keys) }

    private var keys: [Hint] {
        if let offering { return offering.footerHints }
        if let asking { return asking.footerHints }
        switch phase {
        case .intro:
            return [Hint(key: Glyph.enter, label: t("start")), Hint(key: "esc", label: t("back"))]
        case .running, .downloading:
            return [Hint(key: "esc", label: t("cancel"))]
        case .cancelled, .failed:
            return [Hint(key: "esc", label: t("back"))]
        case .done:
            var hints: [Hint] = []
            if recovered, !saved { hints.append(Hint(key: Glyph.enter, label: t("save"))) }
            hints.append(Hint(key: "esc", label: saved ? t("back") : t("discard")))
            return hints
        }
    }

    var recovered: Bool { !(report?.style ?? "").isEmpty }

    nonisolated static func groundToAdd(
        after report: RecoveryReport,
        index: RegionIndex
    ) async -> (region: Region, codes: Int, size: Int64?)? {
        guard report.remainder != nil else { return nil }
        if index.regions.isEmpty { _ = try? await index.load() }
        guard let best = GroundChoice.worth(after: report, index: index) else { return nil }
        return (best.region, best.codes, await RegionFetch.size(of: best.region))
    }

    func handle(_ key: KeyEvent, ctx: AppContext) -> Route {
        if let (answer, regions) = offering.take(key) {
            switch answer {
            case .confirmed: download(regions, ctx)
            case .cancelled:
                stopped()
                message = nil
            case .none: break
            }
            return .none
        }
        if let (answer, leaving) = asking.take(key) {
            return answer == .confirmed ? leaving : .none
        }
        let unsaved = phase == .done && recovered && !saved
        switch (phase, key) {
        case (.intro, .enter):
            start(ctx)
        case (.done, .esc) where unsaved:
            asking = RecoverQuestions.leave(.pop)
        case (.intro, .esc), (.failed, .esc), (.cancelled, .esc), (.done, .esc):
            return .pop
        case (.running, .esc), (.downloading, .esc):
            cancel()
        case (.done, .enter) where unsaved:
            save()
        case (_, .ctrl("c")):
            if phase == .running || phase == .downloading { cancel(); return .none }
            if unsaved { asking = RecoverQuestions.leave(.quit); return .none }
            return .quit
        default: break
        }
        return .none
    }

    func render(into s: Surface, rect: Rect, ctx: AppContext) {
        RecoverView(screen: self).render(into: s, rect: rect, ctx: ctx)
    }

    func stopped() {
        phase = report == nil ? .cancelled : .done
    }

    func start(_ ctx: AppContext) {
        phase = .running
        startedAt = Date()
        progress.move(to: .preparing)
        let log = self.log
        let progress = self.progress
        let img = self.img
        let index = ctx.index
        let anyGround = anyGround
        let leftBefore = report?.remainder
        // Esc cancels the task, the runner and any download.
        let runner = ProcessRunner()
        self.runner = runner
        work = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            do {
                // The pristine rules, not what the last build hid.
                let settings = SettingsStore()
                let maker = StyleMaker(toolchain: Toolchain(settings: settings))
                let neutral = try await maker.neutralRules(log: log, runner: runner)
                defer { FileTools.removeIfPresent(neutral) }
                let report = try await StyleRecovery(
                    img: img,
                    extracts: [],
                    log: log,
                    rulesDirectory: neutral,
                    progress: progress,
                    anyGround: anyGround,
                    lookingForMore: !anyGround
                ).run()
                // The last region settled no code: no more is offered.
                let gained = leftBefore.map { report.settled(of: $0) > 0 } ?? true
                let more = gained ? await Self.groundToAdd(after: report, index: index) : nil
                await MainActor.run {
                    self.report = report
                    self.phase = .done
                    if let more, self.work?.isCancelled != true, let left = report.remainder {
                        self.offering = RecoverQuestions.moreGround(
                            more.region,
                            size: more.size,
                            settling: more.codes,
                            of: left
                        )
                    }
                }
            } catch is CancellationError {
                await MainActor.run { self.stopped() }
            } catch RecoveryTrouble.noExtracts(let frame) {
                await MainActor.run { self.offer(ctx, frame: frame, short: false) }
            } catch let trouble as RecoveryTrouble where trouble.isTooLittleGround {
                log.warn("\(trouble)")
                let frame = MapFrame.of(img)
                await MainActor.run { self.offer(ctx, frame: frame, short: true) }
            } catch  where Task.isCancelled {
                await MainActor.run { self.stopped() }
            } catch let trouble as RecoveryTrouble
                where trouble.damagedExtract.map(SuspectExtract.putAsideDamaged) == true
            {
                log.warn("\(trouble)")
                await MainActor.run { self.start(ctx) }
            } catch {
                await MainActor.run { self.fail(error) }
            }
        }
    }

    func fail(_ error: Error) {
        fail(saying: RecoverFailureWords.of(error))
    }

    /// A report already shown stays up under the message.
    func fail(saying trouble: String) {
        guard report == nil else {
            message = trouble
            messageIsError = true
            phase = .done
            return
        }
        failure = trouble
        phase = .failed
    }

    /// `short`: the run had too little ground; with no region left it goes on with what there is.
    func offer(_ ctx: AppContext, frame: BBox, short: Bool) {
        let index = ctx.index
        let img = img

        work = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            do {
                if index.regions.isEmpty { try await index.load() }
                let next = await GroundChoice(drawn: DrawnGround(of: img), index: index).next(asking: true)
                await MainActor.run {
                    // Esc during the request for the size.
                    guard self.work?.isCancelled != true else { return self.stopped() }
                    if !next.picks.isEmpty {
                        self.offering = RecoverQuestions.download(next.picks)
                    } else if short {
                        self.anyGround = true
                        self.start(ctx)
                    } else {
                        self.fail(
                            saying: next.reached
                                ? t(
                                    "the extracts kmap holds around this map do not cover what it draws (%@)",
                                    frame.display
                                )
                                : t("no region kmap can download overlaps this map (%@)", frame.display)
                        )
                    }
                }
            } catch is CancellationError {
                await MainActor.run { self.stopped() }
            } catch {
                await MainActor.run { self.fail(error) }
            }
        }
    }

    func download(_ regions: [Region], _ ctx: AppContext) {
        phase = .downloading
        startedAt = Date()
        fetching = ""
        let log = self.log
        let downloader = Downloader(log: log)
        self.downloader = downloader
        // The build's connection count, so a stopped download resumes from the same parts.
        let connections = ctx.settings.settings.downloadConnections

        work = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            do {
                let fetched = try await RegionFetch(downloader: downloader, connections: connections).fetch(regions) {
                    region in
                    await MainActor.run { self.fetching = region.name }
                }
                guard fetched else { return await MainActor.run { self.stopped() } }
                await MainActor.run { self.start(ctx) }
            } catch is CancellationError {
                await MainActor.run { self.stopped() }
            } catch {
                await MainActor.run {
                    if self.work?.isCancelled == true {
                        self.stopped()
                    } else {
                        self.fail(error)
                    }
                }
            }
        }
    }

    private func save() {
        func name(_ url: URL) -> String { url.deletingPathExtension().lastPathComponent }
        do {
            let written = try RecoveredStyles().save(report?.style ?? "", to: typ)
            saved = true
            message =
                written == typ
                ? t("the look of this map is saved in %@", name(typ))
                : t("%@ has changes and is kept; the recovered style is saved as %@", name(typ), name(written))
        } catch {
            message = error.localizedDescription
            messageIsError = true
        }
    }

    private func cancel() {
        downloader?.cancel()
        runner?.cancel()
        work?.cancel()
    }
}
