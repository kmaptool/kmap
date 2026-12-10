import Foundation

/// `kmap recover`: a foreign map's look as a kmap style.
struct RecoverCommand {
    let arguments: [String]

    func run() async -> Int32 {
        await CLI.interruptible { await recovering() }
    }

    private func recovering() async -> Int32 {
        let flags = CLI.Flags(arguments, valued: ["extract", "out", "sheet"])
        guard let path = flags.positionals.first, flags.positionals.count == 1 else {
            return CLIOutput.refuse(
                "usage: kmap recover <map.img> [--extract <file.pbf>]… [--more]"
                    + " [--out <style.typ.txt>] [--sheet <file>] [--attach]"
            )
        }
        if let refusal = refusal(of: flags) { return refusal }
        let named = flags.values("extract").map { Paths.expand($0) }
        var attachTo: URL?
        if flags.has("attach") {
            do {
                try StyleRecovery.checkInputs(img: Paths.expand(path), extracts: named)
            } catch {
                return CLIOutput.failure("recover: \(CLIOutput.said(error))")
            }
            let entry = RecoveredStyleOutput.libraryEntry(forMap: path)
            guard let url = entry.url else { return entry.code }
            attachTo = url
        }
        let log = Log(showing: CLIOutput.showing)
        // After the run, a failed one too, whose warnings say why.
        var printer = CLI.LogPrinter()
        let more = flags.has("more")
        var anyGround = false
        var best: RecoveryReport?
        while true {
            do {
                let neutral = try await NeutralRules.unpacked(log: log)
                defer { FileTools.removeIfPresent(neutral) }
                let report = try await StyleRecovery(
                    img: Paths.expand(path),
                    extracts: named,
                    log: log,
                    rulesDirectory: neutral,
                    anyGround: anyGround,
                    lookingForMore: named.isEmpty && !anyGround
                ).run()
                printer.drain(log)
                // The last region settled nothing: no more are read on the same promise.
                let gained = best?.remainder.map { report.settled(of: $0) }
                best = report
                if let gained {
                    guard gained > 0 else {
                        CLILog.line("the region read last settled none of the codes left before it: no more are read")
                        return try finish(report, flags: flags, path: path, attachTo: attachTo)
                    }
                    CLILog.line("the region read last settled \(gained) of the codes left before it")
                }
                guard more else {
                    let worth = RecoverDownloads.groundWorthReading(after: report)
                    let code = try finish(report, flags: flags, path: path, attachTo: attachTo, more: worth)
                    if code == 0, let worth { await RecoverDownloads.adviseMore(worth) }
                    return code
                }
                do {
                    if try await RecoverDownloads.readMore(after: report, log: log) { continue }
                } catch {
                    log.warn(
                        Task.isCancelled
                            ? "stopped: the style is recovered from the ground read before"
                            : "the extra region could not be downloaded: \(CLIOutput.said(error))"
                    )
                    printer.drain(log)
                }
                return try finish(report, flags: flags, path: path, attachTo: attachTo)
            } catch  where best != nil {
                printer.drain(log)
                CLILog.line(
                    Task.isCancelled
                        ? "stopped: the style is recovered from the ground read before"
                        : "reading the extra region failed (\(CLIOutput.said(error))):"
                            + " the style is recovered from the ground read before"
                )
                guard let best, let code = try? finish(best, flags: flags, path: path, attachTo: attachTo) else {
                    return CLIOutput.failure("recover: \(CLIOutput.said(error))")
                }
                return code
            } catch let trouble as RecoveryTrouble
                where named.isEmpty && (trouble.isNoExtracts || trouble.isTooLittleGround)
            {
                printer.drain(log)
                do {
                    if try await RecoverDownloads.downloadRegion(for: Paths.expand(path), log: log) { continue }
                } catch  where Task.isCancelled {
                    return CLIOutput.cancelled()
                } catch {
                    log.warn("the region could not be downloaded: \(CLIOutput.said(error))")
                    printer.drain(log)
                }
                // What the cache holds is read, however little.
                if trouble.isTooLittleGround && !anyGround {
                    anyGround = true
                    continue
                }
                let frame = MapFrame.of(Paths.expand(path))
                return await RecoverSuggestions.suggest(
                    for: frame,
                    path: path,
                    why: trouble.isNoExtracts ? nil : "\(trouble)"
                )
            } catch  where Task.isCancelled {
                return CLIOutput.cancelled()
            } catch {
                printer.drain(log)
                return CLIOutput.failure("recover: \(CLIOutput.said(error))")
            }
        }
    }

    private func refusal(of flags: CLI.Flags) -> Int32? {
        let known: Set<String> = ["extract", "more", "out", "sheet", "attach", "json", "verbose"]
        if let unknown = flags.names.subtracting(known).sorted().first {
            return CLIOutput.refuse("kmap recover does not know --\(unknown)")
        }
        if flags.has("more"), flags.has("extract") {
            return CLIOutput.refuse(
                "--more downloads regions to read beside the cached ones: it does not go with --extract"
            )
        }
        if let bare = ["extract", "out", "sheet"].first(where: { flags.has($0) && flags.value($0) == nil }) {
            return CLIOutput.refuse("--\(bare) needs a value: --\(bare)=<path>")
        }
        for name in ["out", "sheet"] {
            guard let value = flags.value(name) else { continue }
            if FileTools.isDirectory(Paths.expand(value)) {
                return CLIOutput.refuse("--\(name): \(value) is a folder — name a file in it")
            }
            let folder = Paths.expand(value).deletingLastPathComponent()
            if !FileTools.isDirectory(folder) {
                return CLIOutput.refuse("--\(name): no folder \(Paths.display(folder)) to write into")
            }
        }
        return nil
    }

    private func finish(
        _ report: RecoveryReport,
        flags: CLI.Flags,
        path: String,
        attachTo: URL?,
        more: (region: Region, codes: Int)? = nil
    ) throws -> Int32 {
        let ordered = report.outcomes.values.sorted {
            ($0.kind.rawValue, $0.type) < ($1.kind.rawValue, $1.type)
        }
        RecoverReportPrinter.printRecovery(report, ordered: ordered)
        RecoverReportPrinter.reportRecoveryJSON(
            report,
            ordered: ordered,
            path: path,
            out: flags.value("out"),
            more: more
        )
        if let refusal = RecoveredStyleOutput.save(
            report,
            to: flags.value("out"),
            attach: attachTo
        ) {
            return refusal
        }
        // A sheet that will not write costs only itself.
        if let sheet = flags.value("sheet") {
            do {
                try FileTools.write(report.sheet + "\n", to: Paths.expand(sheet))
                CLILog.line("\nsheet -> \(sheet)")
            } catch {
                return CLIOutput.failure("cannot write the sheet to \(sheet): \(ErrorWords.of(error))")
            }
        }
        if !report.style.isEmpty { RecoverReportPrinter.printLeftovers(report) }
        return 0
    }
}
