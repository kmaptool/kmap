import Foundation

/// The OSM sources identified for each foreign code: a map element whose vertex chain matched
/// exactly 1 way or node. 2 distinct clean matches settle a code.
struct Evidence: Sendable {
    /// Keyed by packed `slot`, built per element; the string key is needed only per report line.
    private var table: [Int: CodeEvidence] = [:]
    private(set) var levels = MapLevels()
    /// The holes with an area drawn in them, by the id of the way: of the others the edge alone is drawn.
    private(set) var filledHoles: Set<Int64> = []

    init() {}

    init(codes: [String: CodeEvidence], levels: MapLevels = MapLevels()) {
        self.levels = levels
        for code in codes.values { table[Self.slot(code.kind, code.type)] = code }
    }

    var codes: [String: CodeEvidence] {
        var out: [String: CodeEvidence] = [:]
        out.reserveCapacity(table.count)
        for code in table.values { out[Self.key(code.kind, code.type)] = code }
        return out
    }

    static func key(_ kind: ElementKind, _ type: Int) -> String {
        "\(kind.rawValue)\(String(type, radix: 16))"
    }

    static func slot(_ kind: ElementKind, _ type: Int) -> Int {
        (kind.slot << 32) | type
    }

    static func code(ofSlot slot: Int) -> (kind: ElementKind, type: Int)? {
        let kinds: [ElementKind] = [.point, .line, .area]
        guard let kind = kinds.first(where: { $0.slot == slot >> 32 }) else { return nil }
        return (kind, slot & 0xFFFF_FFFF)
    }

    /// A source seen by 2 workers counts once.
    mutating func merge(_ other: Evidence) {
        filledHoles.formUnion(other.filledHoles)
        for (key, part) in other.table {
            guard var mine = table[key] else { table[key] = part; continue }
            mine.elements += part.elements
            mine.unmatched += part.unmatched
            mine.ambiguous += part.ambiguous
            for (id, tags) in part.sources { mine.sources[id] = tags }
            mine.sightings.merge(part.sightings) { held, other in
                var both = held
                both.add(other)
                return both
            }
            mine.resolutions.merge(part.resolutions, uniquingKeysWith: +)
            table[key] = mine
        }
    }

    /// 1 element against 1 extract. The counts are kept by `tally`: read once per extract, an
    /// element would otherwise be counted several times.
    @discardableResult
    mutating func record(
        _ element: DumpedElement,
        chain: ArraySlice<UInt64>,
        in index: GroundIndex,
        resolution: Int? = nil
    ) -> EvidenceMatch {
        switch element.kind {
        case .point:
            guard let cell = chain.first,
                let slots = index.nodesByCell[cell]
            else { return .unmatched }
            guard slots.count == 1 else { return .ambiguous }
            let node = index.nodes[Int(slots[0])]
            see(element.kind, element.type, node.id, node.tags, resolution.map { SourceSighting(resolution: $0) })
            return .matched
        case .line, .area:
            let found = ElementMatcher.ways(of: chain, in: index, ring: element.kind == .area) {
                filledHoles.insert(index.ways[Int($0)].id)
            }
            guard let best = found.first else { return .unmatched }
            if element.kind == .area, index.isTwofold(best.slot) { return .ambiguous }
            let traced = found.reduce(0) { $0 + $1.aligned }
            for part in found {
                let way = index.ways[Int(part.slot)]
                see(
                    element.kind,
                    element.type,
                    way.id,
                    way.tags,
                    resolution.map {
                        SourceSighting(
                            resolution: $0,
                            extent: element.extent(of: chain, share: part.aligned, of: traced),
                            whole: way.extent(as: element.kind)
                        )
                    }
                )
            }
            return .matched
        }
    }

    /// In place through the defaulting subscript: copying the record out and back copies its
    /// sources twice per element.
    mutating func see(
        _ kind: ElementKind,
        _ type: Int,
        _ id: Int64,
        _ tags: [String: String],
        _ sighting: SourceSighting?
    ) {
        table[Self.slot(kind, type), default: CodeEvidence(kind: kind, type: type)].add(id, tags: tags, sighting)
    }

    mutating func tally(_ dump: ElementDump, coarse: ElementDump, matches: UnsafeBufferPointer<UInt8>) {
        levels = MapLevels(closest: dump.levels, others: coarse.levels)
        for at in 0..<dump.count {
            let element = dump.elements[at]
            let key = Self.slot(element.kind, element.type)
            table[key, default: CodeEvidence(kind: element.kind, type: element.type)].elements += 1
            switch EvidenceMatch(rawValue: matches[at]) ?? .unmatched {
            case .matched: break
            case .ambiguous: table[key]?.ambiguous += 1
            case .unmatched: table[key]?.unmatched += 1
            }
        }
        var counts: [Int16: [Int: Int]] = [:]
        for (element, level) in zip(coarse.elements, coarse.resolutions) {
            counts[level, default: [:]][Self.slot(element.kind, element.type), default: 0] += 1
        }
        for (slot, count) in counts.values.joined() {
            guard let most = table[slot]?.furtherOut, count > most else { continue }
            table[slot]?.furtherOut = count
        }
    }
}
