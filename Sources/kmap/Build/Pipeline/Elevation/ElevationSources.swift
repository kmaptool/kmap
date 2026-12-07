import Foundation

/// In the order tried: the first to answer wins.
struct ElevationSources: Sendable {
    let ids: [String]

    init(_ list: String) {
        ids = list.lowercased().split(separator: ",")
            .map { CopernicusDEM.canonicalSourceID($0.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.isEmpty }
    }

    var steps: [ElevationFetchSource] {
        var steps: [ElevationFetchSource] = []
        for id in ids {
            if let source = DEMSources.named(id) {
                steps.append(.direct(source))
            } else if let resolution = Self.viewfinderResolution(id), resolution == 1 || resolution == 3 {
                if case .viewfinder(let run)? = steps.last {
                    steps[steps.count - 1] = .viewfinder(run + [resolution])
                } else {
                    steps.append(.viewfinder([resolution]))
                }
            }
        }
        return steps
    }

    func left(_ cells: [(lat: Int, lon: Int)], to source: String) -> [(lat: Int, lon: Int)] {
        let earlier = ids.prefix { $0 != source }.compactMap { id in
            DEMSources.named(id)?.cacheDirectory ?? Self.viewfinderResolution(id).map(ViewfinderDEM.cacheDirectory)
        }
        return cells.filter { cell in
            let name = "\(HGTName.of(lat: cell.lat, lon: cell.lon)).hgt"
            return !earlier.contains { FileTools.exists($0.appendingPathComponent(name)) }
        }
    }

    private static func viewfinderResolution(_ id: String) -> Int? {
        id.hasPrefix("view") ? Int(id.dropFirst(4)) : nil
    }
}
