import Foundation

struct ZoomLadders {
    let byTile: [String: [ZoomRung]]
    let unreadable: Int

    init(byTile: [String: [ZoomRung]], unreadable: Int = 0) {
        self.byTile = byTile
        self.unreadable = unreadable
    }

    init(of url: URL, in directory: [ImgContainer.SubFile]) {
        var byTile: [String: [ZoomRung]] = [:]
        var unreadable = 0
        for tre in directory where tre.ext.uppercased() == "TRE" {
            guard let data = ImgContainer.read(tre, from: url),
                let tree = try? SubdivisionTree(data, tile: tre.name)
            else {
                unreadable += 1
                continue
            }
            var shifts: [Int: Int] = [:]
            for division in tree.subdivisions where shifts[division.level] == nil {
                shifts[division.level] = division.shift
            }
            byTile[tre.name] = shifts.sorted { $0.key < $1.key }
                .map { ZoomRung(level: $0.key, resolution: GarminGrid.fullResolution - $0.value) }
        }
        self.init(byTile: byTile, unreadable: unreadable)
    }

    private var shared: [(ladder: [ZoomRung], tiles: Int)] {
        Dictionary(grouping: byTile.values) { $0 }
            .map { (ladder: $0.key, tiles: $0.value.count) }
            .sorted { ($1.tiles, words($0.ladder)) < ($0.tiles, words($1.ladder)) }
    }

    var lines: [String] {
        var out = shared.map { "  zoom ladder ×\($0.tiles): \(words($0.ladder))" }
        if unreadable > 0 { out.append("  \(unreadable) tile(s) could not be read") }
        let resolutions = byTile.values.map { $0.map(\.resolution) }
        guard resolutions.count > 1 else { return out }
        let finest = resolutions.joined().max() ?? 0
        let coarsest = resolutions.joined().min() ?? 0
        out.append(
            "    \(resolutions.count) tile(s), "
                + (Set(resolutions).count == 1 ? "all on the same ladder" : "ladders differ")
                + " · resolutions \(coarsest)…\(finest)"
        )
        return out
    }

    var asData: JSONValue {
        .array(
            shared.map {
                [
                    "tiles": .int($0.tiles),
                    "levels": .array($0.ladder.map { ["level": .int($0.level), "resolution": .int($0.resolution)] })
                ]
            }
        )
    }

    private func words(_ ladder: [ZoomRung]) -> String {
        ladder.map { "L\($0.level)→res \($0.resolution)" }.joined(separator: ", ")
    }
}
