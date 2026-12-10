import Foundation

/// The OSM sources identified for each foreign code: a map element whose vertex chain matched
/// exactly 1 way or node. 2 distinct clean matches settle a code.
struct Evidence: Sendable {
    /// Keyed by packed `slot`, built per element; the string key is needed only per report line.
    private var table: [Int: CodeEvidence] = [:]

    init() {}

    init(codes: [String: CodeEvidence]) {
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
        for (key, part) in other.table {
            guard var mine = table[key] else { table[key] = part; continue }
            mine.elements += part.elements
            mine.unmatched += part.unmatched
            mine.ambiguous += part.ambiguous
            for (id, tags) in part.sources { mine.sources[id] = tags }
            // Half-integer areas sum exactly, however the cores split the work.
            for (id, area) in part.extent { mine.extent[id, default: 0] += area }
            for (id, zoom) in part.sourceZoom {
                // The coarsest sighting: what a stroke is for shows at the far end.
                mine.sourceZoom[id] = min(mine.sourceZoom[id] ?? zoom, zoom)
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
        let key = Self.slot(element.kind, element.type)
        switch element.kind {
        case .point:
            guard let cell = chain.first,
                let slots = index.nodesByCell[cell]
            else { return .unmatched }
            guard slots.count == 1 else { return .ambiguous }
            let node = index.nodes[Int(slots[0])]
            // In place through the defaulting subscript: copying the struct out and back copies
            // its sources twice per element.
            table[key, default: CodeEvidence(kind: element.kind, type: element.type)]
                .sources[node.id] = node.tags
            if let resolution {
                table[key]?.resolutions[resolution, default: 0] += 1
                let held = table[key]?.sourceZoom[node.id]
                table[key]?.sourceZoom[node.id] = min(
                    held ?? Int16(resolution),
                    Int16(resolution)
                )
            }
            return .matched
        case .line, .area:
            guard
                let slot = ElementMatcher.way(
                    of: chain,
                    in: index,
                    ring: element.kind == .area
                )
            else { return .unmatched }
            let way = index.ways[Int(slot)]
            table[key, default: CodeEvidence(kind: element.kind, type: element.type)]
                .sources[way.id] = index.tags(ofWay: slot)
            if element.kind == .area {
                table[key]?.extent[way.id, default: 0] += GarminGrid.area(of: chain)
            }
            if let resolution {
                table[key]?.resolutions[resolution, default: 0] += 1
                let held = table[key]?.sourceZoom[way.id]
                table[key]?.sourceZoom[way.id] = min(
                    held ?? Int16(resolution),
                    Int16(resolution)
                )
            }
            return .matched
        }
    }

    mutating func witness(
        kind: ElementKind,
        type: Int,
        way: Int64,
        tags: [String: String],
        resolution: Int? = nil
    ) {
        table[Self.slot(kind, type), default: CodeEvidence(kind: kind, type: type)]
            .sources[way] = tags
        if let resolution {
            table[Self.slot(kind, type)]?.resolutions[resolution, default: 0] += 1
            let held = table[Self.slot(kind, type)]?.sourceZoom[way]
            table[Self.slot(kind, type)]?.sourceZoom[way] = min(held ?? Int16(resolution), Int16(resolution))
        }
    }

    mutating func tally(_ dump: ElementDump, matches: UnsafeBufferPointer<UInt8>) {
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
    }
}
