import Foundation

enum RecoveredStyleOutput {
    static func writeStyle(of report: RecoveryReport, to out: String?) -> Int32? {
        guard let out else { return nil }
        let url = PathText.expand(out)
        do {
            try FileTools.write(TypEncoder.bytes(of: report.style, codePage: report.codePage), to: url)
        } catch {
            return CLIOutput.failure("recover: \(ErrorWords.of(error))")
        }
        CLILog.line("style -> \(PathText.display(url))")
        return nil
    }

    static func writeSheet(of report: RecoveryReport, to sheet: String?) -> Int32? {
        guard let sheet else { return nil }
        do {
            try FileTools.write(report.sheet + "\n", to: PathText.expand(sheet))
        } catch {
            return CLIOutput.failure("cannot write the sheet to \(sheet): \(ErrorWords.of(error))")
        }
        CLILog.line("\nsheet -> \(sheet)")
        return nil
    }
}
