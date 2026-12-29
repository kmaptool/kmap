import Foundation

struct RecoverCheckCommand: CLICommand {
    let arguments: [String]
    var readsSettings: Bool { true }

    func run() async -> Int32 {
        await Interrupts.cancelling { await check() }
    }

    private func check() async -> Int32 {
        let flags = CLIFlags(arguments, valued: ["extract"])
        if let refused = flags.refusal("recover-check") { return refused }
        guard flags.positionals.count == 2 else {
            return CLIOutput.refuse("usage: kmap recover-check <original.img> <rebuilt.img> [--extract=FILE.pbf]…")
        }
        let original = PathText.expand(flags.positionals[0])
        let rebuilt = PathText.expand(flags.positionals[1])
        let extracts = flags.values("extract").map { PathText.expand($0) }
        do {
            let compared = try await compare(original, with: rebuilt, extracts: extracts)
            return TagComparisonAnswer(compared: compared).give()
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure("recover-check: \(ErrorWords.of(error))")
        }
    }

    private func compare(_ original: URL, with rebuilt: URL, extracts: [URL]) async throws -> TagComparison {
        let log = Log(showing: CLIOutput.showing)
        defer { LogPrinter.printIfVerbose(log) }
        let neutral = try await NeutralRules.unpacked(log: log)
        defer { FileTools.removeIfPresent(neutral) }
        return TagComparison(
            original: try await StyleRecovery(img: original, extracts: extracts, log: log, rulesDirectory: neutral)
                .run(),
            rebuilt: try await StyleRecovery(img: rebuilt, extracts: extracts, log: log, rulesDirectory: neutral).run(),
            theirTyp: typSource(of: original),
            ourTyp: typSource(of: rebuilt)
        )
    }

    private func typSource(of img: URL) -> TypSource? {
        (try? ImgTyp.decoded(in: img)).map { TypSource.parse(TypDecompiler.source($0)) }
    }
}
