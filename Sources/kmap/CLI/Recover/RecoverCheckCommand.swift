import Foundation

/// `kmap recover-check`: 2 maps compared tag by tag.
struct RecoverCheckCommand {
    let arguments: [String]

    func run() async -> Int32 {
        await CLI.interruptible { await checkingRecovery() }
    }

    private func checkingRecovery() async -> Int32 {
        let flags = CLI.Flags(arguments, valued: ["extract"])
        if let refused = flags.refusal("recover-check", knows: ["extract"]) { return refused }
        guard flags.positionals.count == 2 else {
            return CLIOutput.refuse("usage: kmap recover-check <original.img> <rebuilt.img> [--extract=FILE.pbf]…")
        }
        let original = Paths.expand(flags.positionals[0])
        let rebuilt = Paths.expand(flags.positionals[1])
        let extracts = flags.values("extract").map { Paths.expand($0) }
        let log = Log(showing: CLIOutput.showing)
        do {
            let neutral = try await NeutralRules.unpacked(log: log)
            defer { FileTools.removeIfPresent(neutral) }
            let theirs = try await StyleRecovery(img: original, extracts: extracts, log: log, rulesDirectory: neutral)
                .run()
            let ours = try await StyleRecovery(img: rebuilt, extracts: extracts, log: log, rulesDirectory: neutral)
                .run()
            let compared = TagComparison(
                original: theirs,
                rebuilt: ours,
                theirTyp: typSource(of: original),
                ourTyp: typSource(of: rebuilt)
            )
            printComparison(compared)
            return compared.different.isEmpty && compared.missing.isEmpty ? 0 : 1
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure("recover-check: \(error.localizedDescription)")
        }
    }

    private func printComparison(_ compared: TagComparison) {
        CLILog.line("")
        CLILog.line(
            "tags compared: \(compared.same + compared.different.count),"
                + " agreeing \(compared.same), differing \(compared.different.count),"
                + " undrawn by the rebuilt map \(compared.missing.count)"
        )
        for d in compared.different {
            CLILog.line(String(format: "  DIFF  %-40@ theirs %@  ours %@", d.tag as NSString, d.theirs, d.ours))
        }
        for m in compared.missing {
            CLILog.line(
                String(format: "  MISS  %-40@ theirs %@ ×%ld, ours nothing", m.tag as NSString, m.theirs, m.count)
            )
        }
        CLIOutput.result([
            "agreeing": .int(compared.same),
            "differing": .array(
                compared.different.map {
                    ["tag": .string($0.tag), "theirs": .string($0.theirs), "ours": .string($0.ours)]
                }
            ),
            "missing": .array(
                compared.missing.map {
                    ["tag": .string($0.tag), "theirs": .string($0.theirs), "count": .int($0.count)]
                }
            )
        ])
    }

    private func typSource(of img: URL) -> TypSource? {
        ImgContainer.typ(in: img).map { TypSource.parse(TypDecompiler.source($0)) }
    }
}
