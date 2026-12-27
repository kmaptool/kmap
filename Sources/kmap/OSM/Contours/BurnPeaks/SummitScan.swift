import Foundation

/// The peaks and volcanoes with a height, of the nodes of a block.
struct SummitScan: OSMSink {
    private enum Key {
        case natural, ele, eleFeet, name
    }

    private static let keyNames = KnownWords<Key>([
        ("natural", .natural), ("ele", .ele), ("ele:ft", .eleFeet), ("name", .name)
    ])

    let wantedParts: OSMParts = .nodes

    private(set) var summits: [Summit] = []
    private var keys = BlockWords<Key>()
    private var hasNatural = false

    init() {}

    /// Of all the extracts. Sorted by everything in them, as the blocks end in any order.
    static func summits(in urls: [URL], shouldStop: @escaping () -> Bool = { false }) throws -> [Summit] {
        try urls.flatMap { url in
            try PBFReader(url: url, shouldStop: shouldStop).readConcurrently(make: { SummitScan() }).flatMap(\.summits)
        }
        .sorted { ($0.lat, $0.lon, $0.name, $0.ele) < ($1.lat, $1.lon, $1.name, $1.ele) }
    }

    mutating func begin(_ block: OSMBlock) {
        keys = BlockWords(Self.keyNames, in: block.strings)
        hasNatural = keys.contains(.natural)
    }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        guard hasNatural, !tags.isEmpty else { return }
        // The values, as strings of the block.
        var natural: Int32?, ele: Int32?, eleFeet: Int32?, name: Int32?
        for at in stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2) {
            switch keys[tags[at]] {
            case .natural: natural = tags[at + 1]
            case .ele: ele = tags[at + 1]
            case .eleFeet: eleFeet = tags[at + 1]
            case .name: name = tags[at + 1]
            case nil: break
            }
        }
        func text(_ value: Int32?) -> String? { value.map { block.text(Int($0)) } }
        guard let kind = text(natural), kind == "peak" || kind == "volcano",
            let height = SummitHeight.metres(text(ele)) ?? SummitHeight.metres(feet: text(eleFeet))
        else { return }
        summits.append(Summit(lat: lat, lon: lon, ele: height, name: text(name) ?? ""))
    }
}
