import Foundation

extension MakeGPI {
    /// The first pass: the points, and the node ids of the closed ways.
    struct Scan: OSMSink {
        private static let descriptionKeys = ["description:ru", "description", "description:en"]
        private static let poiKeys = [
            "natural", "amenity", "tourism", "historic", "shop", "leisure",
            "man_made", "waterway", "mountain_pass", "information",
            "office", "craft", "aerialway", "place"
        ]

        let prefer: String
        let exclude: (exact: Set<String>, wildcard: Set<String>)

        /// Swift 6.0 makes the memberwise one private because of `keyKinds`.
        init(prefer: String, exclude: (exact: Set<String>, wildcard: Set<String>)) {
            self.prefer = prefer
            self.exclude = exclude
        }

        mutating func take(_ other: Scan) {
            points.append(contentsOf: other.points)
            areaName.append(contentsOf: other.areaName)
            areaWay.append(contentsOf: other.areaWay)
            areaDescription.append(contentsOf: other.areaDescription)
            let base = Int32(areaRefs.count)
            areaRefs.append(contentsOf: other.areaRefs)
            for start in other.areaStart.dropFirst() { areaStart.append(base + start) }
            uninformative += other.uninformative
            excluded += other.excluded
            relationName.append(contentsOf: other.relationName)
            relationDescription.append(contentsOf: other.relationDescription)
            relationOuters.append(contentsOf: other.relationOuters)
            relationInners.append(contentsOf: other.relationInners)
        }

        mutating func clear() {
            points.removeAll(keepingCapacity: true)
            areaName.removeAll(keepingCapacity: true)
            areaWay.removeAll(keepingCapacity: true)
            areaDescription.removeAll(keepingCapacity: true)
            areaRefs.removeAll(keepingCapacity: true)
            areaStart = [0]
            uninformative = 0
            excluded = 0
            relationName.removeAll(keepingCapacity: true)
            relationDescription.removeAll(keepingCapacity: true)
            relationOuters.removeAll(keepingCapacity: true)
            relationInners.removeAll(keepingCapacity: true)
            wayIDs = nil
        }
        var points: [Point] = []
        var uninformative = 0
        var excluded = 0
        /// Of the closed ways.
        var areaWay: [Int64] = []
        var areaName: [String] = []
        var areaDescription: [String] = []
        var areaStart: [Int32] = [0]
        var areaRefs: [Int64] = []

        mutating func node(
            id: Int64,
            lat: Double,
            lon: Double,
            tags: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            // Checked by the keys before a dictionary is made: few tagged nodes are points of
            // interest with a description.
            var interesting = false, described = false
            var at = tags.startIndex
            while at + 1 < tags.endIndex {
                let kind = kind(of: tags[at])
                interesting = interesting || kind == .interest
                described = described || kind == .description
                at += 2
            }
            guard interesting, described else { return }
            var pairs: [String: String] = [:]
            at = tags.startIndex
            while at + 1 < tags.endIndex {
                pairs[block.text(Int(tags[at]))] = block.text(Int(tags[at + 1]))
                at += 2
            }
            if let taken = take(pairs) {
                points.append(
                    Point(
                        lat: lat,
                        lon: lon,
                        name: taken.name,
                        description: taken.description
                    )
                )
            }
        }

        /// To read again only the blocks that may have the ways of multipolygons.
        var wayIDs: ClosedRange<Int64>?

        mutating func way(
            id: Int64,
            refs: ArraySlice<Int64>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            wayIDs = wayIDs.map { min($0.lowerBound, id)...max($0.upperBound, id) } ?? id...id
            guard refs.count >= 4, refs.first == refs.last else { return }
            guard isCandidate(keys) else { return }
            var pairs: [String: String] = [:]
            for (i, key) in keys.enumerated() where i < values.count {
                pairs[block.text(Int(key))] = block.text(Int(values[values.startIndex + i]))
            }
            guard let taken = take(pairs) else { return }
            areaWay.append(id)
            areaName.append(taken.name)
            areaDescription.append(taken.description)
            areaRefs.append(contentsOf: refs)
            areaStart.append(Int32(areaRefs.count))
        }

        /// Of the multipolygons, with the ids of their ways.
        var relationName: [String] = []
        var relationDescription: [String] = []
        var relationOuters: [[Int64]] = []
        var relationInners: [[Int64]] = []
        /// Of the multipolygons whose ways are read, with the node ids of their rings.
        var polygonName: [String] = []
        var polygonDescription: [String] = []
        var polygonRings: [(outers: [[Int64]], inners: [[Int64]])] = []
        /// By the id of an outer way.
        var polygonsOf: [Int64: [Int]] = [:]

        mutating func relation(
            id: Int64,
            memberKinds: ArraySlice<Int32>,
            memberIDs: ArraySlice<Int64>,
            memberRoles: ArraySlice<Int32>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            // The type is checked before a dictionary is made: most relations are routes,
            // boundaries and restrictions.
            var multipolygon = false
            for (i, key) in keys.enumerated() where i < values.count {
                guard let name = block.strings.bytes(Int(key)), name.elementsEqual("type".utf8) else { continue }
                multipolygon =
                    block.strings.bytes(Int(values[values.startIndex + i]))?.elementsEqual("multipolygon".utf8) ?? false
                break
            }
            guard multipolygon, isCandidate(keys) else { return }
            var pairs: [String: String] = [:]
            for (i, key) in keys.enumerated() where i < values.count {
                pairs[block.text(Int(key))] = block.text(Int(values[values.startIndex + i]))
            }
            guard let taken = take(pairs) else { return }
            var outers: [Int64] = [], inners: [Int64] = []
            let roles = memberRoles.map { block.text(Int($0)) }
            for (at, (kind, way)) in zip(memberKinds, memberIDs).enumerated() where kind == 1 {
                // A damaged relation may have fewer roles.
                let role = at < roles.count ? roles[at] : ""
                if role == "outer" || role.isEmpty { outers.append(way) } else if role == "inner" { inners.append(way) }
            }
            guard !outers.isEmpty else { return }
            relationName.append(taken.name)
            relationDescription.append(taken.description)
            relationOuters.append(outers)
            relationInners.append(inners)
        }

        /// The kinds of the strings of the block, found once for all its objects.
        private enum KeyKind { case other, interest, description }
        private var keyKinds: [KeyKind] = []
        private static let interestBytes = poiKeys.map { Array($0.utf8) }
        private static let descriptionBytes = descriptionKeys.map { Array($0.utf8) }

        mutating func begin(_ block: OSMBlock) {
            let strings = block.strings
            keyKinds = (0..<strings.count).map { at in
                guard let bytes = strings.bytes(at), bytes.count >= 4, bytes.count <= 14 else { return .other }
                if Self.interestBytes.contains(where: { $0.count == bytes.count && bytes.elementsEqual($0) }) {
                    return .interest
                }
                if Self.descriptionBytes.contains(where: { $0.count == bytes.count && bytes.elementsEqual($0) }) {
                    return .description
                }
                return .other
            }
        }

        /// A damaged file may have keys outside the strings.
        private func kind(of key: Int32) -> KeyKind {
            keyKinds.indices.contains(Int(key)) ? keyKinds[Int(key)] : .other
        }

        /// Whether the keys have both a point of interest and a description.
        private func isCandidate(_ keys: ArraySlice<Int32>) -> Bool {
            var interesting = false, described = false
            for key in keys {
                let kind = kind(of: key)
                interesting = interesting || kind == .interest
                described = described || kind == .description
            }
            return interesting && described
        }

        /// Nil for an object to be left out.
        private mutating func take(_ tags: [String: String]) -> (name: String, description: String)? {
            guard Self.poiKeys.contains(where: { tags[$0] != nil }) else { return nil }
            var order = Self.descriptionKeys
            let wanted = "description:" + prefer
            if let at = order.firstIndex(of: wanted) {
                order.remove(at: at)
                order.insert(wanted, at: 0)
            }
            guard
                let description = order.compactMap({ tags[$0] })
                    .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
                    .first(where: { !$0.isEmpty })
            else { return nil }

            // Hidden on the map too. Only objects with a description are counted.
            for key in exclude.wildcard where tags[key] != nil {
                excluded += 1
                return nil
            }
            for pair in exclude.exact {
                let parts = pair.split(separator: "=", maxSplits: 1)
                if parts.count == 2, tags[String(parts[0])] == String(parts[1]) {
                    excluded += 1
                    return nil
                }
            }

            var name = tags["name:" + prefer] ?? tags["name"] ?? tags["name:ru"] ?? ""
            guard MakeGPI.worthCarrying(description, name) else {
                uninformative += 1
                return nil
            }
            if name.isEmpty {
                // The kind instead, in Russian on a Russian map.
                for key in Self.poiKeys {
                    guard let value = tags[key] else { continue }
                    name =
                        (prefer == "ru" ? MakeGPI.russianName(key: key, value: value) : nil)
                        ?? value.replacingOccurrences(of: "_", with: " ")
                    break
                }
            }
            return (name, description)
        }

        /// Relations come after ways in a file, so the blocks that may have their ways are read
        /// again. `blobWays` has the range of the way ids of each block, by file.
        mutating func addMultipolygons(
            urls: [URL],
            blobWays: [[ClosedRange<Int64>?]],
            shouldStop: @escaping () -> Bool
        ) throws {
            guard !relationOuters.isEmpty else { return }
            let wanted = Array(Set(relationOuters.joined()).union(relationInners.joined())).sorted()
            func holdsWanted(_ range: ClosedRange<Int64>) -> Bool {
                var low = 0, high = wanted.count
                while low < high {
                    let middle = (low + high) / 2
                    if wanted[middle] < range.lowerBound { low = middle + 1 } else { high = middle }
                }
                return low < wanted.count && wanted[low] <= range.upperBound
            }
            var pieces: [Int64: [Int64]] = [:]
            for (file, url) in urls.enumerated() {
                let ranges = file < blobWays.count ? blobWays[file] : []
                let chosen = Set(ranges.indices.filter { ranges[$0].map(holdsWanted) ?? false })
                let reader = PBFReader(url: url, shouldStop: shouldStop)
                try reader.readInOrder(blobs: chosen, make: { MemberWays(wanted: wanted) }) { part in
                    pieces.merge(part.found) { first, _ in first }
                    part.found.removeAll(keepingCapacity: true)
                }
            }
            for (i, outers) in relationOuters.enumerated() {
                let rings = WaterBodies.closedChains(of: outers.compactMap { pieces[$0] }).filter { $0.count >= 4 }
                guard !rings.isEmpty else { continue }
                let holes = WaterBodies.closedChains(of: relationInners[i].compactMap { pieces[$0] }).filter {
                    $0.count >= 4
                }
                for way in outers { polygonsOf[way, default: []].append(polygonName.count) }
                polygonName.append(relationName[i])
                polygonDescription.append(relationDescription[i])
                polygonRings.append((rings, holes))
            }
        }

        /// The second pass: the places of the closed ways.
        func resolve(urls: [URL], shouldStop: @escaping () -> Bool) throws -> [Point] {
            guard !areaName.isEmpty || !polygonName.isEmpty else { return points }
            let polygonRefs = polygonRings.flatMap { Array($0.outers.joined()) + Array($0.inners.joined()) }
            let wanted = IDSort.unique(of: [areaRefs, polygonRefs])
            let gathered = try urls.map {
                try NodePlacesReader(reader: PBFReader(url: $0, shouldStop: shouldStop)).places(of: wanted)
            }
            func placeOf(_ id: Int64) -> (lat: Double, lon: Double)? {
                for places in gathered { if let place = places.place(of: id) { return place } }
                return nil
            }

            // The largest outer ring without its holes, so that no point is in a courtyard.
            var polygonPoints: [Int: Point] = [:]
            for (i, rings) in polygonRings.enumerated() {
                let outers = rings.outers.map { $0.compactMap(placeOf) }
                guard let outer = outers.max(by: { MakeGPI.area($0) < MakeGPI.area($1) }),
                    let inside = MakeGPI.pointInside(outer, holes: rings.inners.map { $0.compactMap(placeOf) })
                else { continue }
                polygonPoints[i] = Point(
                    lat: inside.lat,
                    lon: inside.lon,
                    name: polygonName[i],
                    description: polygonDescription[i]
                )
            }

            var out = points
            for i in 0..<areaName.count {
                // An outer way with the tags of its multipolygon has 1 point with it. Its own one
                // might be in the courtyard.
                let twin = polygonsOf[areaWay[i]]?.contains {
                    polygonPoints[$0] != nil && polygonName[$0] == areaName[i]
                        && polygonDescription[$0] == areaDescription[i]
                }
                if twin == true { continue }
                let ring = (Int(areaStart[i])..<Int(areaStart[i + 1])).compactMap { placeOf(areaRefs[$0]) }
                guard let inside = MakeGPI.pointInside(ring) else { continue }
                out.append(Point(lat: inside.lat, lon: inside.lon, name: areaName[i], description: areaDescription[i]))
            }
            out += polygonPoints.keys.sorted().compactMap { polygonPoints[$0] }
            return out
        }
    }
}

extension MakeGPI {
    /// The labels of unnamed objects on a Russian map, by `key=value`.
    static let russianLabels: [String: String] = {
        var out: [String: String] = [:]
        for raw in StyleAssets.russianLabels.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let bar = line.firstIndex(of: "|") else { continue }
            out[String(line[line.startIndex..<bar])] = String(line[line.index(after: bar)...])
        }
        return out
    }()

    static func russianName(key: String, value: String) -> String? {
        russianLabels["\(key)=\(value)"] ?? russianExtras["\(key)=\(value)"]
            ?? HideableNames.features["\(key)-\(value)"]
    }

    /// Kinds missing in both lists, and those with a plural in the hide list.
    private static let russianExtras: [String: String] = [
        "natural=tree": "Дерево",
        "amenity=parking": "Парковка",
        "amenity=vending_machine": "Торговый автомат",
        "man_made=lighthouse": "Маяк",
        "man_made=survey_point": "Геодезический пункт",
        "man_made=beacon": "Навигационный знак",
        "office=government": "Госучреждение",
        "leisure=slipway": "Спуск для лодок"
    ]

    /// In square degrees, for either direction.
    static func area(_ ring: [(lat: Double, lon: Double)]) -> Double {
        guard ring.count >= 3 else { return 0 }
        var twice = 0.0
        for i in 0..<ring.count {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            twice += a.lon * b.lat - b.lon * a.lat
        }
        return abs(twice) / 2
    }

    /// The centroid, or where it is outside, as for a crescent, the middle of the widest stretch
    /// inside on its latitude. The centre of the box where there is neither.
    static func pointInside(
        _ ring: [(lat: Double, lon: Double)],
        holes: [[(lat: Double, lon: Double)]] = []
    ) -> (lat: Double, lon: Double)? {
        guard !ring.isEmpty else { return nil }
        let lats = ring.map(\.lat), lons = ring.map(\.lon)
        let box = ((lats.min()! + lats.max()!) / 2, (lons.min()! + lons.max()!) / 2)
        guard ring.count >= 3 else { return box }
        // From the first point: in degrees from 0 the area of a house is lost in the rounding.
        let origin = ring[0]
        var twice = 0.0, cLat = 0.0, cLon = 0.0
        for i in 1..<(ring.count - 1) {
            let a = (lat: ring[i].lat - origin.lat, lon: ring[i].lon - origin.lon)
            let b = (lat: ring[i + 1].lat - origin.lat, lon: ring[i + 1].lon - origin.lon)
            let cross = a.lon * b.lat - b.lon * a.lat
            twice += cross
            cLon += (a.lon + b.lon) * cross
            cLat += (a.lat + b.lat) * cross
        }
        guard abs(twice) > 1e-18 else { return box }
        let centroid = (lat: origin.lat + cLat / (3 * twice), lon: origin.lon + cLon / (3 * twice))
        // A hole may be of another outer ring, outside this one.
        var crossings: [(lon: Double, isOfHole: Bool)] = []
        for (number, edges) in ([ring] + holes).enumerated() {
            for i in 0..<edges.count {
                let a = edges[i], b = edges[(i + 1) % edges.count]
                if (a.lat > centroid.lat) == (b.lat > centroid.lat) { continue }
                crossings.append((a.lon + (b.lon - a.lon) * (centroid.lat - a.lat) / (b.lat - a.lat), number > 0))
            }
        }
        crossings.sort { $0.lon < $1.lon }
        var widest: (from: Double, to: Double)?
        var isInRing = false, isInHole = false
        for (here, next) in zip(crossings, crossings.dropFirst()) {
            if here.isOfHole { isInHole.toggle() } else { isInRing.toggle() }
            guard isInRing, !isInHole else { continue }
            if here.lon <= centroid.lon && centroid.lon <= next.lon { return centroid }
            if next.lon - here.lon > (widest.map { $0.to - $0.from } ?? -1) { widest = (here.lon, next.lon) }
        }
        guard let widest else { return box }
        return (centroid.lat, (widest.from + widest.to) / 2)
    }
}
