import Foundation

struct ExtractProgress: BuildStep {
    let context: BuildContext

    func settleOnCache(_ job: ExtractJob) {
        let size = Fmt.bytes(job.cached.size)
        board.set(.download, .running, t("cached") + " · " + size, fraction: job.part(1))
    }

    func checksum(of file: URL, saying what: String) throws -> String {
        board.detail(.download, what)
        return try Downloader.md5(of: file, shouldStop: control.stopAsked) { fraction in
            board.detail(.download, what + " · " + Fmt.percent(fraction))
        }
    }
}
