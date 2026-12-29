import Foundation

/// The venue nodes of a block, and the places of its nodes for the ways of `VenueShapes`.
struct VenueNodes: OSMSink {
    let wantedParts: OSMParts = .nodes

    var nodes = BlockNodes()
    var venues: [VenueNode] = []
    private var words = BlockWords<VenueWord>()

    mutating func begin(_ block: OSMBlock) { words = BlockWords(VenueReader.words, in: block.strings) }

    mutating func node(
        id: Int64,
        lat latitude: Double,
        lon longitude: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        nodes.node(id: id, lat: latitude, lon: longitude, tags: tags, block: block)
        let first = tags.startIndex
        guard
            let venue = VenueReader.venue(
                block,
                words: words,
                count: tags.count / 2,
                { (tags[first + 2 * $0], tags[first + 2 * $0 + 1]) }
            )
        else { return }
        venues.append(VenueNode(id: id, venue: venue, x: longitude, y: latitude))
    }

    mutating func clear() {
        nodes.clear()
        venues.removeAll(keepingCapacity: true)
    }
}
