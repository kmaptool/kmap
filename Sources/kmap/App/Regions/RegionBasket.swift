import Foundation

/// The regions marked for 1 map, in the order of marking: the first gives the map its name. None is
/// inside another.
struct RegionBasket {
    private(set) var ids: [String] = []

    var isEmpty: Bool { ids.isEmpty }
    var count: Int { ids.count }

    func contains(_ region: Region) -> Bool { ids.contains(region.id) }

    func regions(in index: RegionIndex) -> [Region] { ids.compactMap(index.region) }

    /// Marks or unmarks the region. It replaces the marked ones inside it.
    /// - Returns: the message, if any.
    mutating func toggle(_ region: Region, in index: RegionIndex) -> String? {
        guard region.pbfURL != nil else {
            return t("%@ has no extract of its own — open it and mark inside", region.name)
        }
        if let at = ids.firstIndex(of: region.id) {
            ids.remove(at: at)
            return nil
        }
        if let outer = ids.first(where: { index.isAncestor($0, of: region.id) }) {
            return t("%@ already covers that", index.region(outer)?.name ?? outer)
        }
        let before = ids.count
        ids.removeAll { index.isAncestor(region.id, of: $0) }
        let inside = before - ids.count
        ids.append(region.id)
        return inside == 0 ? nil : tn("%2$@ replaces %1$d marked inside it", inside, region.name)
    }

    mutating func clear() { ids.removeAll() }

    /// Of the regions with a known size.
    @MainActor
    func download(_ sizes: ExtractSizes) -> (bytes: Int64, isWhole: Bool) {
        let known = ids.compactMap { sizes[$0] }
        return (known.reduce(0, +), known.count == ids.count)
    }
}
