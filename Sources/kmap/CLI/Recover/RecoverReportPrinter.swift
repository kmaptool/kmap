import Foundation

enum RecoverReportPrinter {
    private static let outcomeStatusColumn = 14
    private static let kindColumn = 8
    /// Printed; the JSON lists them all.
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
                "\(code)  \(o.status.rawValue.padding(toLength: outcomeStatusColumn, withPad: " ", startingAt: 0))"
                    + " witnesses=\(o.witnesses)/\(o.elements)"
                    + (o.zooms.map { " " + $0 } ?? "")
                    + (o.meaning.isEmpty ? "" : "  \(o.meaning)")
            )
        }
    }

    static func printLeftovers(_ report: RecoveryReport) {
        if !report.contested.isEmpty {
            CLILog.line("")
            CLILog.line("one number of ours, several looks of theirs (the winner first):")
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
        CLILog.line("their style draws these, and kmap's rules have no number for them:")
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

    static func reportRecoveryJSON(
        _ report: RecoveryReport,
        ordered: [CodeOutcome],
        path: String,
        out: String?,
        more: (region: Region, codes: Int)? = nil
    ) {
        CLIOutput.result([
            "map": .string(Paths.expand(path).path),
            "frame": frameAsData(report.frame),
            "extracts": .array(report.extracts.map { .string($0.path) }),
            "elements": .int(report.elements),
            "outcomes": .array(
                ordered.map { outcome in
                    [
                        "kind": .string(String(outcome.kind.rawValue)),
                        "type": .int(outcome.type),
                        "hex": .string(String(format: "0x%05x", outcome.type)),
                        "status": .string(outcome.status.rawValue),
                        "witnesses": .int(outcome.witnesses),
                        "elements": .int(outcome.elements),
                        "unmatched": .int(outcome.unmatched),
                        "ambiguous": .int(outcome.ambiguous),
                        "meaning": .string(outcome.meaning)
                    ]
                }
            ),
            "sheet": .string(report.sheet),
            "contested": .array(
                report.contested.map { port in
                    [
                        "kind": .string(port.kind.rawValue), "ours": .int(port.ours),
                        "theirs": .int(port.theirs), "meaning": .string(port.meaning),
                        "witnesses": .int(port.witnesses),
                        "rivals": .array(
                            port.rivals.map {
                                [
                                    "theirs": .int($0.theirs), "meaning": .string($0.meaning),
                                    "witnesses": .int($0.witnesses)
                                ]
                            }
                        )
                    ]
                }
            ),
            "uncovered": .array(
                report.uncovered.map { entry in
                    [
                        "kind": .string(entry.kind.rawValue),
                        "theirs": .int(entry.theirs),
                        "hex": .string(String(format: "0x%05x", entry.theirs)),
                        "meaning": .string(entry.meaning),
                        "witnesses": .int(entry.witnesses)
                    ]
                }
            ),
            "out": .of(out),
            "more": more.map { ["region": .string($0.region.id), "codes": .int($0.codes)] } ?? .null
        ])
    }

    static func frameAsData(_ frame: BBox) -> JSONValue {
        [
            "minLat": .double(frame.minLat),
            "minLon": .double(frame.minLon),
            "maxLat": .double(frame.maxLat),
            "maxLon": .double(frame.maxLon)
        ]
    }

    private static func kindCell(_ kind: MapElementKind) -> String {
        kind.rawValue.padding(toLength: kindColumn, withPad: " ", startingAt: 0)
    }
}
