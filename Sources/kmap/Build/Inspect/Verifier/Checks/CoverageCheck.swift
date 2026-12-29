import Foundation

enum CoverageCheck {
    /// Nil for a map without tiles.
    static func finding(of url: URL, files: [ImgSubFile]) -> MapFinding? {
        guard let coverage = MapCoverage.check(MapTiles.of(url, files: files)) else { return nil }
        guard !coverage.holes.isEmpty else {
            return MapFinding(
                .ok,
                "coverage",
                t("%d tile(s) cover their own box, %d sample(s) checked", coverage.tiles.count, coverage.sampled)
            )
        }
        let first = coverage.holes.prefix(3).map { String(format: "%.2f %.2f", $0.lat, $0.lon) }
            .joined(separator: ", ")
        return MapFinding(
            .fail,
            "coverage",
            t(
                "%d of %d sample(s) fall in no tile — blank ground at %@",
                coverage.holes.count,
                coverage.sampled,
                first
            )
        )
    }
}
