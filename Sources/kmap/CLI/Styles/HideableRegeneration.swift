import Foundation

struct HideableRegeneration: Sendable {
    let points: URL?
    let out: String?
    let quiet: Bool

    func run() async -> Int32 {
        do {
            if let points {
                let made = try HideableGenerator.catalogue(fromPoints: String(contentsOf: points, encoding: .utf8))
                guard made.features > 0 else {
                    return CLIOutput.failure("no hideable features in \(Paths.display(points))")
                }
                try report(made)
                return 0
            }
            guard Toolchain(settings: CLISettings.store()).findMkgmap() != nil else {
                return CLIOutput.refuse(
                    t("mkgmap is needed to read the rules the catalogue is built from — run `kmap install mkgmap`")
                )
            }
            let log = Log(showing: CLIOutput.showing)
            let rules = try await NeutralRules.unpacked(log: log)
            defer { FileTools.removeIfPresent(rules) }
            let points = try String(contentsOf: rules.appendingPathComponent("points"), encoding: .utf8)
            // A printed catalogue may be redirected to a file: no other output.
            if !quiet, out != nil {
                var printer = LogPrinter()
                printer.drain(log)
            }
            try report(HideableGenerator.catalogue(fromPoints: points))
            return 0
        } catch  where Task.isCancelled {
            return CLIOutput.cancelled()
        } catch {
            return CLIOutput.failure(ErrorWords.of(error))
        }
    }

    private func report(_ made: GeneratedCatalogue) throws {
        if let out {
            try FileTools.write(made.text, to: URL(fileURLWithPath: out))
            CLILog.line(t("%@: %d hideable feature(s) across %d key(s)", out, made.features, made.keys))
        } else {
            CLILog.write(made.text)
        }
        CLIOutput.result([
            "out": .of(out), "features": .int(made.features),
            "keys": .int(made.keys),
            "text": out == nil ? .string(made.text) : .null
        ])
    }
}
