import Foundation

struct CoverageAnswer {
    private static let mostHolesShown = 40

    let report: MapCoverage.Report
    let map: URL
    let step: Double

    func give(listingTiles: Bool) -> Int32 {
        if listingTiles { listTiles() }
        summarize()
        CLIOutput.result(asData())
        return report.holes.isEmpty ? 0 : CLIExit.failed
    }

    private func listTiles() {
        for tile in report.tiles {
            CLILog.line(
                String(
                    format: "%@  %9.4f %9.4f  ->  %9.4f %9.4f",
                    tile.name,
                    tile.minLat,
                    tile.minLon,
                    tile.maxLat,
                    tile.maxLon
                )
            )
        }
    }

    private func summarize() {
        CLILog.line(
            String(
                format: "covered: %.4f %.4f -> %.4f %.4f   (%d tiles)",
                report.minLat,
                report.minLon,
                report.maxLat,
                report.maxLon,
                report.tiles.count
            )
        )
        CLILog.line(t("%d of %d sample(s) fall in no tile", report.holes.count, report.sampled))
        for hole in report.holes.prefix(Self.mostHolesShown) {
            CLILog.line(String(format: "  hole %.2f %.2f", hole.lat, hole.lon))
        }
        if report.holes.count > Self.mostHolesShown {
            CLILog.line(t("  ... and %d more", report.holes.count - Self.mostHolesShown))
        }
    }

    private func asData() -> JSONValue {
        [
            "map": .string(map.path),
            "tiles": .array(
                report.tiles.map {
                    [
                        "name": .string($0.name), "minLat": .double($0.minLat),
                        "minLon": .double($0.minLon), "maxLat": .double($0.maxLat),
                        "maxLon": .double($0.maxLon)
                    ]
                }
            ),
            "covered": BoxData.of(
                BBox(minLon: report.minLon, minLat: report.minLat, maxLon: report.maxLon, maxLat: report.maxLat)
            ),
            "sampled": .int(report.sampled),
            "holes": .array(report.holes.map { ["lat": .double($0.lat), "lon": .double($0.lon)] }),
            "step": .double(step)
        ]
    }
}
