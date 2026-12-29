import Foundation

/// Checks a finished map without a device.
enum MapVerifier {
    static func verify(_ url: URL) -> MapReport {
        let files = ImgContainer.directory(of: url)
        if let refusal = refusal(of: url) { return MapReport(url: url, findings: [refusal]) }
        let size = Fmt.bytes(FileTools.size(of: url))
        let parts = TileParts(files)
        let findings = [
            MapFinding(.ok, "container", "\(files.count) sub-file(s), \(size)"),
            CoverageCheck.finding(of: url, files: files),
            parts.drawing,
            parts.routing,
            parts.elevation,
            SearchIndexCheck.finding(in: files),
            TypCheck.finding(of: url, files: files),
            SettlementCheck.finding(of: url)
        ]
        return MapReport(url: url, findings: findings.compactMap { $0 })
    }

    /// Of a file that is no whole map.
    private static func refusal(of url: URL) -> MapFinding? {
        guard FileTools.exists(url) else { return MapFinding(.fail, "file", "not found") }
        guard ImgContainer.isImg(url) else {
            return MapFinding(.fail, "container", "not a Garmin IMG — no DSKIMG signature")
        }
        guard ImgContainer.isWhole(url, headers: false) else {
            return MapFinding(.fail, "container", "cut short: its directory lists data past the end")
        }
        return nil
    }
}
