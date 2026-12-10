import Foundation

/// Where no OSM data at hand matches the map: the downloads that would, named rather than fetched.
enum RecoverSuggestions {
    private static let mostSuggested = 6
    private static let bytesPerMB = 1_048_576.0

    /// `held`: the regions holding some of the map are all cached.
    static func nothingToSuggest(held: Bool) -> String {
        held
            ? "and the extracts kmap holds around this map do not cover what it draws"
                + " - pass the extract of the region the map shows with --extract"
            : "and no region kmap can download overlaps it either"
    }

    static func suggest(for frame: BBox, path: String, why: String? = nil) async -> Int32 {
        CLILog.error("recover: \(why ?? "no downloaded OSM data matches \(frame.display)")")
        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            CLILog.line("pass an extract of the map's region with --extract=<file.osm.pbf>")
            return CLIOutput.failure("the list of downloadable regions did not load: \(CLIOutput.said(error))")
        }
        let drawn = DrawnGround(of: Paths.expand(path))
        var listed: Set<String> = []
        let choice = GroundChoice(drawn: drawn, index: index)
        let holding = choice.toRead() + choice.toName()
        let wanted =
            holding
            .filter { !CachedExtracts.holds($0.region) && listed.insert($0.region.id).inserted }
            .prefix(mostSuggested)
        guard !wanted.isEmpty else { return CLIOutput.failure(nothingToSuggest(held: !holding.isEmpty)) }
        CLIOutput.result([
            "needsExtract": .bool(true),
            "frame": RecoverReportPrinter.frameAsData(frame),
            "suggested": .array(
                wanted.map { candidate in
                    [
                        "region": .string(candidate.region.id),
                        "share": .double(candidate.share),
                        "drawnBytes": .double(candidate.drawn),
                        "inside": .double(candidate.inside)
                    ]
                }
            )
        ])
        CLILog.line(
            "\nRegions holding a quarter of the map's data between them are ground enough,"
                + " the one holding the most first - download with:"
        )
        for candidate in wanted {
            CLILog.line(
                String(
                    format: "  kmap build %@  (holds %.0f%% of the map's data, %.1f MB of it)",
                    candidate.region.id,
                    candidate.share * 100,
                    candidate.drawn / bytesPerMB
                )
            )
        }
        CLILog.line("\nor pass an extract of your own with --extract=<file.osm.pbf>")
        return 1
    }
}
