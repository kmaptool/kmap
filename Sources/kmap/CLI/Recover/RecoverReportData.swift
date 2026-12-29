import Foundation

enum RecoverReportData {
    static func of(
        _ report: RecoveryReport,
        ordered: [CodeOutcome],
        path: String,
        out: String?,
        libraryStyle: URL? = nil,
        more: (region: Region, codes: Int)? = nil
    ) -> JSONValue {
        [
            "map": .string(PathText.expand(path).path),
            "frame": BoxData.of(report.frame),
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
            "libraryStyle": .of(libraryStyle?.path),
            "more": more.map { ["region": .string($0.region.id), "codes": .int($0.codes)] } ?? .null
        ]
    }
}
