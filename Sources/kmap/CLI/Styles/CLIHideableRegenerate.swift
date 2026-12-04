import Foundation

/// The hide catalogue made again from a new style. Printed, or written to `--out`.
extension CLI {
    static func regenerateHideable(_ flags: Flags) async -> Int32 {
        let quiet = flags.has("quiet") || flags.value("out") == nil
        let settings = SettingsStore()
        let toolchain = Toolchain(settings: settings)
        if flags.value("points") == nil, toolchain.findMkgmap() == nil {
            return CLIOutput.refuse(
                t("mkgmap is needed to read the rules the catalogue is built from — run `kmap install mkgmap`")
            )
        }
        // No style is needed.
        if let given = flags.value("points") {
            do {
                let points = try String(contentsOfFile: given, encoding: .utf8)
                try reportCatalogue(HideableGenerator.catalogue(fromPoints: points), out: flags.value("out"))
                return 0
            } catch {
                return CLIOutput.failure("\(CLIOutput.said(error))")
            }
        }
        let log = Log(showing: CLIOutput.showing)
        do {
            let staging = try await StyleMaker(toolchain: toolchain).neutralRules(log: log, runner: ProcessRunner())
            defer { FileTools.removeIfPresent(staging) }
            let points = try String(contentsOf: staging.appendingPathComponent("points"), encoding: .utf8)
            try reportCatalogue(HideableGenerator.catalogue(fromPoints: points), out: flags.value("out"))
            if !quiet {
                for line in log.snapshot().suffix(3) { CLILog.line("  \(line.text)") }
            }
            return 0
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure("\(CLIOutput.said(error))")
        }
    }

    private static func reportCatalogue(_ made: GeneratedCatalogue, out: String?) throws {
        if let out {
            try FileTools.write(made.text, to: URL(fileURLWithPath: out))
            CLILog.line(t("%@: %d hideable feature(s) across %d key(s)", out, made.features, made.keys))
        } else {
            CLILog.write(made.text)
        }
        // The text goes nowhere else.
        CLIOutput.result([
            "out": .of(out), "features": .int(made.features),
            "keys": .int(made.keys),
            "text": out == nil ? .string(made.text) : .null
        ])
    }
}
