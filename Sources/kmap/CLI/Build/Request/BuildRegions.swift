enum BuildRegions {
    static let noneNamed = "usage: kmap build <region-id>[+<region-id>…] [options]"

    /// - Parameter ids: joined by `+`, repeats dropped.
    static func named(_ ids: String, in index: RegionIndex) throws -> [Region] {
        var named: Set<String> = []
        return try ids.split(separator: "+").map(String.init).filter { named.insert($0).inserted }.map { id in
            guard let found = index.region(id) else {
                throw BuildRefusal(why: "region not found: \(id) — see `kmap regions \(id)`")
            }
            return found
        }
    }

    static func buildable(_ ids: String, in index: RegionIndex) throws -> [Region] {
        let regions = try named(ids, in: index)
        guard !regions.isEmpty else { throw BuildRefusal(why: noneNamed) }
        if let bare = regions.first(where: { $0.pbfURL == nil }) {
            throw BuildRefusal(why: "\(bare.name) has no downloadable extract — pick a sub-region")
        }
        return regions
    }

    /// Region id to country id: the ancestor under a continent.
    static func countries(of regions: [Region], in index: RegionIndex) -> [String: String] {
        var out: [String: String] = [:]
        for region in regions {
            var current = region
            while let parentID = current.parentID, let parent = index.region(parentID), parent.parentID != nil {
                current = parent
            }
            out[region.id] = current.id
        }
        return out
    }
}
