import Foundation

struct CodeEvidence {
    var kind: ElementKind
    var type: Int
    /// By OSM id, so a way drawn on 5 levels counts once.
    var sources: [Int64: [String: String]] = [:]
    var elements = 0
    /// How many elements the zoomed-out level with the most of them has.
    var furtherOut = 0
    var unmatched = 0
    var ambiguous = 0
    /// Identified elements per resolution: a road set for the zoomed-out levels shows as a code
    /// living only at the coarse end.
    var resolutions: [Int: Int] = [:]
    /// Of each source: 1 code may draw 2 meanings, 1 meaning a different code per zoom.
    var sightings: [Int64: SourceSighting] = [:]

    /// - Parameter sighting: nil where the zoom is not known.
    mutating func add(_ id: Int64, tags: [String: String], _ sighting: SourceSighting?) {
        sources[id] = tags
        guard let sighting else { return }
        sightings[id, default: SourceSighting(resolution: sighting.finest)].add(sighting)
        resolutions[sighting.finest, default: 0] += 1
    }
}
