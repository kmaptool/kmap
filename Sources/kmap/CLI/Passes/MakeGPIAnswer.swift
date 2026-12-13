import Foundation

struct MakeGPIAnswer {
    let report: MakeGPI.Report
    let destination: URL

    func give() {
        var notes = ["\(report.fromNodes) from nodes, \(report.fromAreas) from areas"]
        if report.uninformative > 0 { notes.append("\(report.uninformative) dropped as uninformative") }
        if report.excluded > 0 { notes.append("\(report.excluded) omitted as hidden") }
        CLILog.line(
            String(
                format: "%d described POI(s) → %@ (%.1f kB)%@",
                report.written,
                destination.lastPathComponent as NSString,
                Double(report.bytes) / 1000.0,
                ("; " + notes.joined(separator: ", ")) as NSString
            )
        )
        CLIOutput.result([
            "out": .string(destination.path),
            "written": .int(report.written),
            "bytes": .int(report.bytes),
            "fromNodes": .int(report.fromNodes),
            "fromAreas": .int(report.fromAreas),
            "uninformative": .int(report.uninformative),
            "excluded": .int(report.excluded)
        ])
    }
}
