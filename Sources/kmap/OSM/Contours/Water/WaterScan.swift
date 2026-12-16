import Foundation

/// Water of an extract as rings, in 3 passes: multipolygons, ways, nodes. Relations come last in a
/// file, so the ways of a lake are not known before a pass over them.
enum WaterScan {
    static func bodies(
        in url: URL,
        shouldStop: @escaping () -> Bool = { false },
        progress: ProgressReport = .silent
    ) throws -> WaterBodies {
        let course = Self.course
        let lakes = try readMultipolygons(
            in: url,
            shouldStop: shouldStop,
            progress: progress.part(.relations, of: course)
        )
        let ways = try readWays(
            in: url,
            members: lakes.memberIDs,
            shouldStop: shouldStop,
            progress: progress.part(.ways, of: course)
        )
        let wanted = IDSort.unique(of: [ways.refs])
        guard !wanted.isEmpty else {
            progress(1)
            return WaterBodies()
        }
        let reader = PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(.nodes, of: course))
        let places = try NodePlacesReader(reader: reader).places(of: wanted)
        let bodies = assemble(lakes, ways, places)
        progress(1)
        return bodies
    }

    private enum Step: Hashable, Sendable {
        case relations, ways, nodes, rings
    }

    /// Seconds on Germany.
    private static let course = ProgressCourse<Step>([
        (.relations, 8.7), (.ways, 5.8), (.nodes, 2.7), (.rings, 1.0)
    ])

    // MARK: Multipolygons

    struct Multipolygons {
        /// By relation. An island is an inner ring.
        var members: [[(way: Int64, island: Bool)]] = []
        /// The ways of all the relations, sorted.
        var memberIDs: [Int64] = []
    }

    private static func readMultipolygons(
        in url: URL,
        shouldStop: @escaping () -> Bool,
        progress: ProgressReport
    ) throws -> Multipolygons {
        var found = Multipolygons()
        var reader = PBFReader(url: url, shouldStop: shouldStop)
        reader.progress = progress
        try reader.readInOrder(make: { Relations() }) { part in
            found.members.append(contentsOf: part.members)
            part.members.removeAll(keepingCapacity: true)
        }
        found.memberIDs = IDSort.unique(of: [found.members.flatMap { $0.map(\.way) }])
        return found
    }

    private struct Relations: OSMSink {
        let wantedParts: OSMParts = .relations
        var members: [[(way: Int64, island: Bool)]] = []

        mutating func relation(
            id: Int64,
            memberKinds: ArraySlice<Int32>,
            memberIDs: ArraySlice<Int64>,
            memberRoles: ArraySlice<Int32>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            var isMultipolygon = false, isWater = false
            for (key, value) in zip(keys, values) {
                let word = block.text(Int(key))
                if word == "type" {
                    isMultipolygon = block.text(Int(value)) == "multipolygon"
                } else if WaterBodies.isWater(key: word, value: block.text(Int(value))) {
                    isWater = true
                }
            }
            guard isMultipolygon, isWater else { return }
            var ways: [(way: Int64, island: Bool)] = []
            for ((kind, member), role) in zip(zip(memberKinds, memberIDs), memberRoles)
            where kind == wayKind {
                ways.append((member, block.text(Int(role)) == "inner"))
            }
            if !ways.isEmpty { members.append(ways) }
        }

        /// As in `OSMMemberKind`.
        private let wayKind: Int32 = 1
    }

    // MARK: Ways

    struct Ways {
        var ids: [Int64] = []
        /// Water by its own tags, not only a member.
        var standalone: [Bool] = []
        var starts: [Int32] = [0]
        var refs: [Int64] = []
    }

    private static func readWays(
        in url: URL,
        members: [Int64],
        shouldStop: @escaping () -> Bool,
        progress: ProgressReport
    ) throws -> Ways {
        var found = Ways()
        var reader = PBFReader(url: url, shouldStop: shouldStop)
        reader.progress = progress
        try reader.readInOrder(make: { WaySink(members: members) }) { part in
            found.ids.append(contentsOf: part.found.ids)
            found.standalone.append(contentsOf: part.found.standalone)
            let base = Int32(found.refs.count)
            found.refs.append(contentsOf: part.found.refs)
            for start in part.found.starts.dropFirst() { found.starts.append(base + start) }
            part.found = Ways()
        }
        return found
    }

    private struct WaySink: OSMSink {
        let wantedParts: OSMParts = .ways
        /// Sorted.
        let members: [Int64]
        var found = Ways()

        mutating func way(
            id: Int64,
            refs list: ArraySlice<Int64>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            var water = false
            if list.count >= WaterBodies.fewestRingPoints, list.first == list.last {
                for (key, value) in zip(keys, values)
                where WaterBodies.isWater(key: block.text(Int(key)), value: block.text(Int(value))) {
                    water = true
                    break
                }
            }
            guard water || isMember(id) else { return }
            found.ids.append(id)
            found.standalone.append(water)
            found.refs.append(contentsOf: list)
            found.starts.append(Int32(found.refs.count))
        }

        private func isMember(_ id: Int64) -> Bool {
            var low = 0, high = members.count
            while low < high {
                let middle = (low + high) / 2
                if members[middle] < id { low = middle + 1 } else { high = middle }
            }
            return low < members.count && members[low] == id
        }
    }

    // MARK: Joining the passes

    private static func assemble(
        _ lakes: Multipolygons,
        _ ways: Ways,
        _ places: NodePlaces
    ) -> WaterBodies {
        var bodies = WaterBodies()
        func ring(of chain: some Sequence<Int64>, island: Bool, standalone: Bool, group: Int32 = -1) -> WaterBodies.Ring
        {
            var points: [Float] = []
            for id in chain {
                guard let place = places.place(of: id) else { continue }
                points.append(Float(place.lat))
                points.append(Float(place.lon))
            }
            return WaterBodies.Ring(points: points, island: island, standalone: standalone, group: group)
        }

        // A shore with water tags of its own is not filled again: that would flood the islands.
        let shores = Set(lakes.members.joined().filter { !$0.island }.map(\.way))
        var chainOf: [Int64: Range<Int>] = [:]
        for (at, id) in ways.ids.enumerated() {
            let range = Int(ways.starts[at])..<Int(ways.starts[at + 1])
            chainOf[id] = range
            if ways.standalone[at], !shores.contains(id) {
                bodies.add(ring(of: ways.refs[range], island: false, standalone: true))
            }
        }
        for (group, relation) in lakes.members.enumerated() {
            for island in [false, true] {
                let pieces = relation.filter { $0.island == island }
                    .compactMap { chainOf[$0.way].map { Array(ways.refs[$0]) } }
                for chain in WaterBodies.closedChains(of: pieces) {
                    bodies.add(ring(of: chain, island: island, standalone: false, group: Int32(group)))
                }
            }
        }
        return bodies
    }
}
