import Foundation

struct VerifyListing {
    private static let labelColumn = 14

    let report: MapVerifier.Report

    func give() -> JSONValue {
        CLILog.line("\n\(report.url.lastPathComponent)")
        for finding in report.findings {
            let label = finding.label.padded(to: Self.labelColumn)
            CLILog.line("  \(mark(finding.level))  \(label)  \(finding.detail)")
        }
        return [
            "file": .string(report.url.lastPathComponent),
            "path": .string(report.url.path),
            "ok": .bool(!report.failed),
            "findings": .array(
                report.findings.map {
                    [
                        "level": .string("\($0.level)"),
                        "label": .string($0.label),
                        "detail": .string($0.detail)
                    ]
                }
            )
        ]
    }

    private func mark(_ level: MapVerifier.Finding.Level) -> String {
        switch level {
        case .ok: return "ok  "
        case .warn: return "warn"
        case .fail: return "FAIL"
        }
    }
}
