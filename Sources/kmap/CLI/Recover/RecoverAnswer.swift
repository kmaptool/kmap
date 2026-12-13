import Foundation

struct RecoverAnswer {
    let report: RecoveryReport
    let request: RecoverRequest
    let libraryStyle: URL?
    let more: (region: Region, codes: Int)?

    private var hasNothingToSave: Bool { report.style.isEmpty && (request.out != nil || libraryStyle != nil) }

    func give() -> Int32 {
        let ordered = report.outcomes.values.sorted { ($0.kind.rawValue, $0.type) < ($1.kind.rawValue, $1.type) }
        RecoverReportPrinter.printRecovery(report, ordered: ordered)
        // Each output is written whatever becomes of the others.
        let unsaved = hasNothingToSave ? CLIOutput.failure("recover: nothing to save — no style was recovered") : nil
        let unwritten = unsaved ?? RecoveredStyleOutput.writeStyle(of: report, to: request.out)
        let updated = unsaved == nil ? libraryStyle.map { RecoverLibrary.update($0, with: report) } : nil
        let noSheet = RecoveredStyleOutput.writeSheet(of: report, to: request.sheet)
        CLIOutput.result(
            RecoverReportData.of(
                report,
                ordered: ordered,
                path: request.path,
                out: unwritten == nil ? request.out : nil,
                libraryStyle: updated?.style,
                more: more
            )
        )
        if let failure = unwritten ?? updated?.code ?? noSheet { return failure }
        if !report.style.isEmpty { RecoverReportPrinter.printLeftovers(report) }
        return 0
    }
}
