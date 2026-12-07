import Foundation

/// Closes the board and the log of a build that ended, however it ended.
struct BuildEnd: BuildStep {
    let context: BuildContext

    /// - Returns: the words of the failure; none for a success or a cancel.
    func close(error: Error?) -> String? {
        if error == nil { control.forgetCancel() }
        if error is CancellationError { control.markCancelled() }
        let cancelled = control.wasCancelled
        // Or the running stage keeps its spinner.
        if error != nil { board.stop(cancelled ? t("cancelled") : t("failed")) }
        if cancelled {
            log.warn("build cancelled")
        } else if let error {
            log.error(ErrorWords.of(error))
        } else {
            log.ok("build finished")
            if Measured.reported { timings.lines(of: board.stages).forEach { log.append($0) } }
        }
        board.close()
        guard let error, !cancelled else { return nil }
        return ErrorWords.of(error)
    }
}
