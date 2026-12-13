import Foundation

enum RecoverReportPrinter {
    private static let outcomeStatusColumn = 14
    private static let kindColumn = 8
    /// The JSON lists them all.
    private static let mostUncoveredShown = 40

    static func printRecovery(_ report: RecoveryReport, ordered: [CodeOutcome]) {
        CLILog.line("")
        CLILog.line("frame     \(report.frame.display)")
        CLILog.line("extracts  \(report.extracts.map(\.lastPathComponent).joined(separator: ", "))")
        CLILog.line("elements  \(report.elements)")
        CLILog.line("")
        for o in ordered {
            let code = String(format: "%@ 0x%05x", String(o.kind.rawValue), o.type)
            CLILog.line(
                "\(code)  \(o.status.rawValue.padded(to: outcomeStatusColumn))"
                    + " witnesses=\(o.witnesses)/\(o.elements)"
                    + (o.zooms.map { " " + $0 } ?? "")
                    + (o.meaning.isEmpty ? "" : "  \(o.meaning)")
            )
        }
    }

    static func printLeftovers(_ report: RecoveryReport) {
        if !report.contested.isEmpty {
            CLILog.line("")
            CLILog.line("1 kmap code, several pictures in the style of the map (the one used is first):")
            for port in report.contested {
                let rivals = port.rivals.map {
                    "\($0.meaning) <- 0x\(String($0.theirs, radix: 16)) (\($0.witnesses))"
                }.joined(separator: ", ")
                CLILog.line(
                    "  \(kindCell(port.kind)) 0x\(String(port.ours, radix: 16))"
                        + "  \(port.meaning) <- 0x\(String(port.theirs, radix: 16))"
                        + " (\(port.witnesses))  over  \(rivals)"
                )
            }
        }
        guard !report.uncovered.isEmpty else { return }
        CLILog.line("")
        CLILog.line("drawn by the style of the map, without a code in the kmap rules:")
        for entry in report.uncovered.prefix(mostUncoveredShown) {
            CLILog.line(
                "  \(kindCell(entry.kind)) 0x\(String(entry.theirs, radix: 16))"
                    + "  \(entry.meaning) — \(entry.witnesses) seen"
            )
        }
        if report.uncovered.count > mostUncoveredShown {
            CLILog.line("  … and \(report.uncovered.count - mostUncoveredShown) more")
        }
    }

    private static func kindCell(_ kind: MapElementKind) -> String {
        kind.rawValue.padded(to: kindColumn)
    }
}
