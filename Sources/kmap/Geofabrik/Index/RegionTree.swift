/// The regions, each with those in it.
struct RegionTree {
    /// A damaged index may have a cycle of parents.
    private static let mostParents = 12

    let regions: [String: Region]
    /// Of the regions without a parent, by name.
    let rootIDs: [String]

    init() {
        regions = [:]
        rootIDs = []
    }

    init(_ found: [Region]) {
        var regions = Dictionary(found.map { ($0.id, $0) }) { $1 }
        for (id, region) in regions {
            if let parent = region.parentID { regions[parent]?.childIDs.append(id) }
        }
        let names = regions.mapValues(\.name)
        for id in regions.keys where regions[id]?.hasChildren == true {
            regions[id]?.childIDs.sort { (names[$0] ?? $0, $0) < (names[$1] ?? $1, $1) }
        }
        rootIDs = regions.values.filter { $0.parentID.map { regions[$0] == nil } ?? true }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
            .map(\.id)
        self.regions = regions
    }

    /// Those at the root for nil.
    func children(of id: String?) -> [Region] {
        (id.flatMap { regions[$0]?.childIDs } ?? rootIDs).compactMap { regions[$0] }
    }

    /// True for the region itself too.
    func isAncestor(_ ancestor: String, of id: String) -> Bool { ids(from: id).contains(ancestor) }

    /// The region and those it is in, the nearest first.
    func line(of id: String) -> [Region] { ids(from: id).compactMap { regions[$0] } }

    /// The id of the ancestor under a continent, or of the region itself.
    func country(of id: String) -> String { line(of: id).last { $0.parentID != nil }?.id ?? id }

    private func ids(from id: String) -> [String] {
        Array(sequence(first: id) { regions[$0]?.parentID }.prefix(Self.mostParents))
    }
}
