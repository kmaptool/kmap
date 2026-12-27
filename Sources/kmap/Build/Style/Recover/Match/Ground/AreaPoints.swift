/// Whether the map has a point for an area too, as mkgmap adds on request: a car park has the icon
/// of 1 that is mapped as a node.
struct AreaPoints {
    /// About 600 m.
    private static let square: UInt64 = 8

    /// By meaning.
    private(set) var areas: [String: AreaTally] = [:]
    /// By meaning: those that have a key too.
    private(set) var having: [String: [String: AreaTally]] = [:]
    /// The meanings whose nodes are drawn, nil for any. A point inside an area of another may be of anything.
    var drawn: Set<String>?

    private var telling: AreaPoints { drawn.map { drawn in only { drawn.contains($0) } } ?? self }

    static func += (one: inout AreaPoints, other: AreaPoints) {
        one.areas.merge(other.areas, uniquingKeysWith: +)
        one.having.merge(other.having) { $0.merging($1, uniquingKeysWith: +) }
    }

    /// - Parameters:
    ///   - points: those that no node was found at.
    ///   - nodes: the meanings of the nodes by slot.
    ///   - meanings: of the ways by slot, nil for one that is no evidence.
    ///   - made: when the map was made, as in `GroundCensus`. Of the areas edited since see `AreaVotes`.
    static func count(
        _ index: GroundIndex,
        meanings: [String?],
        points: [(cell: UInt64, type: Int)],
        nodes: [String?] = [],
        made: Int64? = nil,
        stop: StopFlag
    ) -> AreaPoints {
        let places = Dictionary(grouping: points) { CoarseLattice.quantize($0.cell, shift: square) }
        let nodes = nodePlaces(index, meanings: nodes)
        let parts = Machine.cores
        return Lanes.map(parts, lanes: parts) { part in
            var found = AreaPoints()
            for slot in stride(from: part, to: index.ways.count, by: parts) where !stop.isRaised {
                let way = index.ways[slot]
                guard way.isClosed, let meaning = meanings[slot] else { continue }
                let isLater = !GroundCensus.isOnTheMap(way.edited, made: made)
                let numbers = numbers(of: places, in: way.cells), own = DeriveKeys.key(of: meaning)
                let hasNode = nodes[meaning].map { has($0, in: way.cells) } ?? false
                found.areas[meaning, default: AreaTally()]
                    .add(numbers, hasNode: hasNode, isLater: isLater)
                for key in way.tags.keys where key != own {
                    found.having[meaning, default: [:]][key, default: AreaTally()]
                        .add(numbers, hasNode: hasNode, isLater: isLater)
                }
            }
            return found
        }
        .reduce(into: AreaPoints()) { $0 += $1 }
    }

    /// The venues without a point for most of their areas, those with few areas told by all such, and
    /// which of their areas have one after all. kmap has none for other areas.
    /// - Parameter pictures: the numbers that draw a tag, nil where they are not known.
    func absent(pictures: (String) -> Set<Int>?) -> [(tag: String, pointed: PointedAreas)] {
        let telling = telling
        let venues = telling.areas.filter { AreaPOIPass.venues.contains(DeriveKeys.key(of: $0.key)) }
            .map { tag, areas in
                let numbers = pictures(tag)
                return (tag: tag, numbers: numbers, count: areas.count(numbers))
            }
            .filter { $0.count.told.areas > 0 }.sorted { $0.tag < $1.tag }
        let isRareAbsent = venues.map(\.count).filter { !$0.told.isTelling }.reduce(AreaVotes(), +).told.isAbsent
        return venues.compactMap { tag, numbers, count in
            let ofRare = isRareAbsent ? PointedAreas.none : .all
            let pointed =
                count.told.isTelling ? Self.pointed(count, telling.having[tag] ?? [:], by: numbers) : ofRare
            return pointed == .all ? nil : (tag, pointed)
        }
    }

    /// The kinds besides the venues with a point of their nodes for most of their areas, and which of the
    /// areas have it. Where most have a node of their own, a village twice in the data, there are none:
    /// the name would be there twice.
    /// Those of a kind without drawn nodes tell too: many lakes and cemeteries are areas alone.
    /// - Parameter pictures: as in `absent`.
    func present(pictures: (String) -> Set<Int>?) -> [(tag: String, pointed: PointedAreas)] {
        areas.sorted { $0.key < $1.key }.compactMap { tag, areas in
            guard !AreaPOIPass.venues.contains(DeriveKeys.key(of: tag)), let numbers = pictures(tag) else { return nil }
            let count = areas.count(numbers, isAlone: true)
            guard count.told.isTelling else { return nil }
            let pointed = Self.pointed(count, having[tag] ?? [:], by: numbers, isAlone: true)
            return pointed == .none ? nil : (tag, pointed)
        }
    }

    /// Which areas with the tag, or with any value of its key, have the point of the number: they tell of
    /// themselves, whatever their nodes. Those of too few are told by the points of all areas. Of too few
    /// in all nothing is known, and only the venues have one, as in kmap.
    func pointed(_ tag: String, by number: Int) -> PointedAreas {
        let own = meaning(tag), count = own.count([number])
        if count.told.isTelling {
            let having = own.having.values.reduce(into: [:]) { $0.merge($1, uniquingKeysWith: +) }
            return Self.pointed(count, having, by: [number])
        }
        let all = telling.count(nil).told, isVenue = AreaPOIPass.venues.contains(DeriveKeys.key(of: tag))
        let isPointed = all.isTelling ? !all.isAbsent : isVenue
        return isPointed ? .all : .none
    }

    /// Whether most areas that mean the tag, or any value of its key, and have the other key too are
    /// without a point of the number.
    func isAbsent(_ number: Int, from tag: String, having key: String) -> Bool {
        meaning(tag).having.values.compactMap { $0[key]?.count([number]) }.reduce(AreaVotes(), +).told.isAbsent
    }

    /// Whether areas with the key that mean something else have a point for that beside the one of the number:
    /// a hotel has its icon and its house number.
    /// - Parameter pictures: as in `absent`. Areas that mean what has no picture, or the number, do not tell.
    func isBesideOthers(_ number: Int, key: String, pictures: (String) -> Set<Int>?) -> Bool {
        var votes = AreaVotes()
        for (meaning, tallies) in telling.having where DeriveKeys.key(of: meaning) != key {
            guard let own = pictures(meaning), !own.contains(number), let tally = tallies[key] else { continue }
            votes = votes + tally.beside(number, own)
        }
        let count = votes.told
        return count.isTelling && count.pointed * 2 > count.areas
    }

    func count(_ numbers: Set<Int>?) -> AreaVotes { areas.values.reduce(AreaVotes()) { $0 + $1.count(numbers) } }

    func only(where isWanted: (String) -> Bool) -> AreaPoints {
        var some = AreaPoints()
        some.areas = areas.filter { isWanted($0.key) }
        some.having = having.filter { isWanted($0.key) }
        return some
    }

    /// Those of the tag, or of any value of its key.
    private func meaning(_ tag: String) -> AreaPoints {
        let key = DeriveKeys.key(of: tag), isFamily = tag == key + "=*"
        return only { $0 == tag || isFamily && DeriveKeys.key(of: $0) == key }
    }

    /// By most of them, unless a second tag tells of most of those that are otherwise.
    private static func pointed(
        _ votes: AreaVotes,
        _ having: [String: AreaTally],
        by numbers: Set<Int>?,
        isAlone: Bool = false
    ) -> PointedAreas {
        let basis = votes.basis, all = votes.count(by: basis)
        let otherwise = min(all.pointed, all.areas - all.pointed)
        var best = (wrong: Double(otherwise) * DeriveThresholds.sameElements, pointed: PointedAreas?.none)
        for (key, areas) in having.sorted(by: { $0.key < $1.key }) {
            let held = areas.count(numbers, isAlone: isAlone).count(by: basis), rest = all - held
            // As many as a rule of its own needs: with fewer some tag always fits by chance.
            guard min(held.areas, rest.areas) >= DeriveThresholds.fewestOutright, held.isAbsent != rest.isAbsent,
                RuleCondition.isWritable(key: key)
            else { continue }
            let (with, without) = rest.isAbsent ? (held, rest) : (rest, held)
            let wrong = Double(with.areas - with.pointed + without.pointed)
            if wrong < best.wrong { best = (wrong, rest.isAbsent ? .having(key) : .lacking(key)) }
        }
        return best.pointed ?? (all.isAbsent ? .none : .all)
    }

    /// By meaning and square.
    private static func nodePlaces(_ index: GroundIndex, meanings: [String?]) -> [String: [UInt64: [UInt64]]] {
        zip(index.nodes, meanings).reduce(into: [:]) { places, node in
            guard let meaning = node.1 else { return }
            let place = CoarseLattice.quantize(node.0.cell, shift: square)
            places[meaning, default: [:]][place, default: []].append(node.0.cell)
        }
    }

    private static func has(_ nodes: [UInt64: [UInt64]], in ring: [UInt64]) -> Bool {
        var isFound = false
        look(at: nodes, around: ring) { near in
            isFound = isFound || near.contains { GarminGrid.isInside($0, of: ring) }
        }
        return isFound
    }

    /// Of the points inside the ring, each number once.
    private static func numbers(of places: [UInt64: [(cell: UInt64, type: Int)]], in ring: [UInt64]) -> [Int] {
        var found: [Int] = []
        look(at: places, around: ring) { near in
            for point in near where !found.contains(point.type) && GarminGrid.isInside(point.cell, of: ring) {
                found.append(point.type)
            }
        }
        return found.sorted()
    }

    /// In the squares that the ring reaches.
    private static func look<Place>(at places: [UInt64: [Place]], around ring: [UInt64], _ look: ([Place]) -> Void) {
        guard !places.isEmpty, !ring.isEmpty else { return }
        var south = Int32.max, north = Int32.min, west = Int32.max, east = Int32.min
        for corner in ring {
            let (lat, lon) = CoarseLattice.units(of: CoarseLattice.quantize(corner, shift: square))
            (south, north) = (min(south, lat), max(north, lat))
            (west, east) = (min(west, lon), max(east, lon))
        }
        // Of a district there are more squares than of the points.
        if (Int(north) - Int(south) + 1) * (Int(east) - Int(west) + 1) < places.count {
            for lat in south...north {
                for lon in west...east { look(places[GarminGrid.pack(latUnit: lat, lonUnit: lon)] ?? []) }
            }
        } else {
            for (place, near) in places {
                let (lat, lon) = CoarseLattice.units(of: place)
                if south <= lat, lat <= north, west <= lon, lon <= east { look(near) }
            }
        }
    }
}
