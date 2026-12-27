import Foundation

/// Recovers a style, reading the map again after every region downloaded for it.
struct RecoverRun {
    private let request: RecoverRequest
    private let libraryStyle: URL?
    private let log = Log(showing: CLIOutput.showing)
    private var printer = LogPrinter()
    /// Whether the cached extracts are used however small their share of the map.
    private var anyGround = false
    private var best: RecoveryReport?
    /// The cached extracts found damaged; each is fetched again once.
    private var damaged: Set<URL> = []

    init(request: RecoverRequest, libraryStyle: URL?) {
        self.request = request
        self.libraryStyle = libraryStyle
    }

    consuming func run() async -> Int32 {
        while true {
            do {
                if let code = try await readMap() { return code }
            } catch {
                if let code = await recover(from: error) { return code }
            }
        }
    }

    /// Nil to read the map again.
    private mutating func readMap() async throws -> Int32? {
        let report = try await recovered()
        printer.drain(log)
        let before = best?.remainder
        best = report
        if let before {
            let gained = report.settled(of: before)
            guard gained > 0 else {
                CLILog.line("the last region read determined none of the remaining codes: no more regions are read")
                return finish(report)
            }
            CLILog.line("the last region read determined \(gained) of the remaining codes")
        }
        guard request.downloadsMore else {
            let worth = RecoverDownloads.groundWorthReading(after: report)
            let code = finish(report, more: worth)
            if code == 0, !CLIOutput.isJSON, let worth { await RecoverDownloads.adviseMore(worth) }
            return code
        }
        do {
            if try await RecoverDownloads.readMore(after: report, log: log) { return nil }
        } catch {
            log.warn(
                Task.isCancelled
                    ? "stopped: the style is recovered from the ground read before"
                    : "the extra region could not be downloaded: \(ErrorWords.of(error))"
            )
            printer.drain(log)
        }
        return finish(report)
    }

    private func recovered() async throws -> RecoveryReport {
        let rules = try await NeutralRules.unpacked(log: log)
        defer { FileTools.removeIfPresent(rules) }
        return try await StyleRecovery(
            img: request.map,
            extracts: request.extracts,
            log: log,
            rulesDirectory: rules,
            anyGround: anyGround,
            lookingForMore: request.extracts.isEmpty && !anyGround
        ).run()
    }

    /// Nil to read the map again.
    private mutating func recover(from error: Error) async -> Int32? {
        if let best {
            printer.drain(log)
            CLILog.line(
                Task.isCancelled
                    ? "stopped: the style is recovered from the ground read before"
                    : "reading the extra region failed (\(ErrorWords.of(error))):"
                        + " the style is recovered from the ground read before"
            )
            return finish(best)
        }
        if request.extracts.isEmpty, let trouble = error as? RecoveryTrouble,
            trouble.isNoExtracts || trouble.isTooLittleGround
        {
            return await findGround(after: trouble)
        }
        if request.extracts.isEmpty, let extract = (error as? RecoveryTrouble)?.damagedExtract,
            damaged.insert(extract).inserted, SuspectExtract.putAsideDamaged(extract)
        {
            log.warn("the downloaded map data in \(extract.lastPathComponent) was damaged on disk")
            return nil
        }
        if Task.isCancelled { return CLIOutput.cancelled() }
        printer.drain(log)
        return CLIOutput.failure("recover: \(ErrorWords.of(error))")
    }

    /// Nil to read the map again.
    private mutating func findGround(after trouble: RecoveryTrouble) async -> Int32? {
        printer.drain(log)
        do {
            if try await RecoverDownloads.downloadRegion(for: request.map, log: log) { return nil }
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            log.warn("the region could not be downloaded: \(ErrorWords.of(error))")
            printer.drain(log)
        }
        if trouble.isTooLittleGround, !anyGround {
            anyGround = true
            return nil
        }
        return await RecoverSuggestions.suggest(
            for: MapFrame.of(request.map),
            path: request.path,
            why: trouble.isNoExtracts ? nil : "\(trouble)"
        )
    }

    private func finish(_ report: RecoveryReport, more: (region: Region, codes: Int)? = nil) -> Int32 {
        RecoverAnswer(report: report, request: request, libraryStyle: libraryStyle, more: more).give()
    }
}
