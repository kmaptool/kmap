/// The files of each tile of a map, by their kinds.
struct TileParts {
    private static let kinds: Set<String> = ["TRE", "RGN", "LBL", "NET", "NOD", "DEM"]
    /// No tile is drawn without them.
    private static let drawn: Set<String> = ["TRE", "RGN", "LBL"]

    private let kinds: [String: Set<String>]

    init(_ files: [ImgSubFile]) {
        kinds = files.reduce(into: [:]) { kinds, file in
            let kind = file.ext.uppercased()
            if Self.kinds.contains(kind) { kinds[file.name, default: []].insert(kind) }
        }
    }

    var drawing: MapFinding {
        guard !kinds.isEmpty else { return MapFinding(.fail, "tiles", "no map tiles — this map draws nothing") }
        let incomplete = kinds.filter { !$0.value.isSuperset(of: Self.drawn) }.keys.sorted()
        guard !incomplete.isEmpty else { return MapFinding(.ok, "tiles", "\(kinds.count), all with TRE/RGN/LBL") }
        return MapFinding(
            .fail,
            "tiles",
            "\(incomplete.count) of \(kinds.count) incomplete: " + incomplete.prefix(4).joined(separator: ", ")
        )
    }

    var routing: MapFinding {
        let count = count(with: ["NET", "NOD"])
        return count == 0
            ? MapFinding(.warn, "routing", "no NET/NOD — the map cannot navigate, only display")
            : MapFinding(.ok, "routing", "\(count)/\(kinds.count) tile(s) routable")
    }

    var elevation: MapFinding {
        let count = count(with: ["DEM"])
        return count == 0
            ? MapFinding(.warn, "DEM layer", "absent — no shaded relief or elevation profile")
            : MapFinding(.ok, "DEM layer", "\(count)/\(kinds.count) tile(s)")
    }

    private func count(with wanted: Set<String>) -> Int { kinds.values.count { $0.isSuperset(of: wanted) } }
}
