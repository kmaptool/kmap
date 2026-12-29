import Foundation

/// Regions by a part of the name or the id, in any case of letters.
enum RegionSearch {
    /// An earlier hit goes first, then a shorter name. A hit in the id, and a region without an
    /// extract, count as so many characters later.
    private static let idPenalty = 20, noExtractPenalty = 50
    /// The weight of 1 character before the hit, against 1 of the length of the name.
    private static let offsetWeight = 100

    static func find(_ query: String, in regions: some Sequence<Region>, limit: Int) -> [Region] {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return [] }
        let scored = regions.compactMap { region in score(region, for: query).map { (score: $0, region: region) } }
        return scored.sorted { ($0.score, $0.region.name, $0.region.id) < ($1.score, $1.region.name, $1.region.id) }
            .prefix(limit)
            .map(\.region)
    }

    /// Less is better.
    private static func score(_ region: Region, for query: String) -> Int? {
        let hit =
            offset(of: query, in: region.name.lowercased())
            ?? offset(of: query, in: region.id.lowercased()).map { $0 + idPenalty }
        guard let hit else { return nil }
        let penalty = region.pbfURL == nil ? noExtractPenalty : 0
        return (hit + penalty) * offsetWeight + region.name.lowercased().count
    }

    private static func offset(of query: String, in text: String) -> Int? {
        text.range(of: query).map { text.distance(from: text.startIndex, to: $0.lowerBound) }
    }
}
