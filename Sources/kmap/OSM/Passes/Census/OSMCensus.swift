import Foundation

/// Counts the ways that the road repair reads from an extract, and the addresses. Without the
/// obstacles mapped as relations.
struct OSMCensus: OSMSink {
    private enum AddressKey {
        case housenumber
    }

    private static let addressKeys = KnownWords<AddressKey>([("addr:housenumber", .housenumber)])

    var nodes = 0
    var ways = 0
    var roads = 0
    var roadPoints = 0
    var obstacles = 0
    var obstaclePoints = 0
    /// Nodes and ways with a house number, which the address search of mkgmap is made from.
    var addresses = 0

    private var roadKeys = BlockWords<RoadWayKey>()
    private var addressKeys = BlockWords<AddressKey>()
    private var hasHousenumbers = false

    init() {}

    mutating func begin(_ block: OSMBlock) {
        roadKeys = BlockWords(RoadWayTags.keys, in: block.strings)
        addressKeys = BlockWords(Self.addressKeys, in: block.strings)
        hasHousenumbers = addressKeys.contains(.housenumber)
    }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        nodes += 1
        if !tags.isEmpty { countAddress(tags, every: 2, before: tags.endIndex - 1) }
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        ways += 1
        countAddress(keys, every: 1, before: keys.startIndex + min(keys.count, values.count))
        guard refs.count >= RoadNetwork.leastPoints else { return }
        let tags = RoadWayTags(keys: keys, values: values, kinds: roadKeys)
        if tags.isRoutable(in: block) {
            roads += 1
            roadPoints += refs.count
        } else if tags.obstacle(in: block) != nil {
            obstacles += 1
            obstaclePoints += refs.count
        }
    }

    /// Counts the object if a string of `strings` before `end` is the key of a house number.
    @inline(__always)
    private mutating func countAddress(_ strings: ArraySlice<Int32>, every step: Int, before end: Int) {
        guard hasHousenumbers else { return }
        var at = strings.startIndex
        while at < end {
            if addressKeys[strings[at]] == .housenumber {
                addresses += 1
                return
            }
            at += step
        }
    }
}
