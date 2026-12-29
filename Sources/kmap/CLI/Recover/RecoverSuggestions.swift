import Foundation

enum RecoverSuggestions {
    private static let mostSuggested = 6
    private static let bytesPerMB = 1_048_576.0

    /// - Parameter held: whether every region with data of the map is cached.
    static func nothingToSuggest(held: Bool) -> String {
        held
            ? "and the downloaded extracts around this map do not cover its area"
                + " — pass the extract of the region shown on the map with --extract"
            : "and no downloadable region overlaps it either"
    }

    static func suggested(of stances: [RegionStance]) -> [RegionStance] {
        var listed: Set<String> = []
        return Array(
            stances.filter { listed.insert($0.region.id).inserted }
                .sorted { ($0.share, $1.region.id) > ($1.share, $0.region.id) }
                .prefix(mostSuggested)
        )
    }

    static func suggest(for frame: BBox, path: String, why: String? = nil) async -> Int32 {
        let why = "recover: \(why ?? "no downloaded OSM data matches \(frame.display)")"
        let index = RegionIndex()
        do {
            try await index.load()
        } catch {
            if Task.isCancelled { return CLIOutput.cancelled() }
            CLILog.line("pass an extract of the map's region with --extract=<file.osm.pbf>")
            return CLIOutput.failure(why + ", and the list of regions did not load: \(ErrorWords.of(error))")
        }
        let drawn = DrawnGround(of: PathText.expand(path))
        let choice = GroundChoice(drawn: drawn, index: index)
        let holding = choice.toRead() + choice.toName()
        let wanted = suggested(of: holding.filter { !CachedExtracts.holds($0.region) })
        guard !wanted.isEmpty else { return CLIOutput.failure(why + ", " + nothingToSuggest(held: !holding.isEmpty)) }
        let code = CLIOutput.failure(why)
        CLIOutput.result([
            "needsExtract": .bool(true),
            "frame": BoxData.of(frame),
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
            "\nRegions with \(Int(StyleRecovery.leastShare * 100))% of the map's data in total are enough, largest share first — download with:"
        )
        for candidate in wanted {
            CLILog.line(
                String(
                    format: "  kmap build %@  (%.0f%% of the map's data, %.1f MB)",
                    candidate.region.id,
                    candidate.share * 100,
                    candidate.drawn / bytesPerMB
                )
            )
        }
        CLILog.line("\nor pass an extract of your own with --extract=<file.osm.pbf>")
        return code
    }
}
