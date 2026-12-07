import Foundation

struct TilePacker {
    var mode: SplitMode
    var axis: SplitAxis
    var slug: String
    var regions: [Region] = []
    var countryOf: [String: String] = [:]

    func groups(_ tiles: [PackedTile], upTo limit: Int64) -> [PackedGroup] {
        let order = order(of: tiles)
        guard !order.isEmpty else { return [] }
        switch mode {
        case .fitCard:
            return named(pack(order, tiles, upTo: limit))
        case .count(let wanted):
            return named(share(order, tiles, into: wanted))
        case .perRegion, .perCountry:
            var keys: [String] = []
            var byKey: [String: [Int]] = [:]
            for index in order {
                let key = key(of: tiles[index])
                if byKey[key] == nil { keys.append(key) }
                byKey[key, default: []].append(index)
            }
            return keys.flatMap { key in
                // 1 region can still exceed the limit.
                let files = pack(byKey[key] ?? [], tiles, upTo: limit)
                return files.enumerated().map { index, members in
                    PackedGroup(name: files.count == 1 ? key : "\(key)-part\(index + 1)", members: members)
                }
            }
        }
    }

    func partNames(count: Int) -> [String] {
        guard count > 1 else { return [slug] }
        guard count == 2 else { return (1...count).map { "\(slug)-part\($0)" } }
        return (axis == .longitude ? ["west", "east"] : ["south", "north"]).map { "\(slug)-\($0)" }
    }

    /// Along the longer side, so each file holds ground that joins up.
    private func order(of tiles: [PackedTile]) -> [Int] {
        let middles = tiles.map { tile in
            axis == .longitude ? tile.bbox.minLon + tile.bbox.maxLon : tile.bbox.minLat + tile.bbox.maxLat
        }
        return tiles.indices.sorted { (middles[$0], tiles[$0].id) < (middles[$1], tiles[$1].id) }
    }

    private func named(_ files: [[Int]]) -> [PackedGroup] {
        zip(partNames(count: files.count), files).map { PackedGroup(name: $0, members: $1) }
    }

    private func key(of tile: PackedTile) -> String {
        let region = TileRegion(regions: regions).id(of: tile.bbox) ?? slug
        guard case .perCountry = mode else { return FileTools.slugify(region) }
        return FileTools.slugify(countryOf[region] ?? region)
    }

    private func pack(_ order: [Int], _ tiles: [PackedTile], upTo limit: Int64) -> [[Int]] {
        guard !order.isEmpty else { return [] }
        var out: [[Int]] = []
        var current: [Int] = []
        var size: Int64 = 0
        for index in order {
            if !current.isEmpty, size + tiles[index].bytes > limit {
                out.append(current)
                current = []
                size = 0
            }
            current.append(index)
            size += tiles[index].bytes
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    private func share(_ order: [Int], _ tiles: [PackedTile], into count: Int) -> [[Int]] {
        let wanted = max(1, min(count, order.count))
        guard wanted > 1 else { return [order] }
        // Shared afresh after each file, so a heavy early one does not starve the last.
        var left = Double(order.reduce(Int64(0)) { $0 + max(1, tiles[$1].bytes) })

        var out: [[Int]] = []
        var current: [Int] = []
        var size: Double = 0
        for (position, index) in order.enumerated() {
            current.append(index)
            size += Double(max(1, tiles[index].bytes))
            let files = wanted - out.count
            guard files > 1 else { continue }
            let remaining = order.count - position - 1
            if (size >= left / Double(files) && remaining >= files - 1) || remaining == files - 1 {
                out.append(current)
                left -= size
                current = []
                size = 0
            }
        }
        if !current.isEmpty { out.append(current) }
        return out
    }
}
