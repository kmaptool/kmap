import Foundation

/// The folders of .hgt tiles for the road repair, the first one first.
enum TerrainSource: Sendable {
    case folders([URL])
    /// The tiles are downloaded during the scans.
    case awaited(Gate<[URL]>)

    /// Nil without elevation. `idleness` is used only for a real wait: on a rebuild the tiles are
    /// on the disk.
    func terrain(idleness: Idleness) -> Terrain? {
        let folders =
            switch self {
            case .folders(let folders): folders
            case .awaited(let gate): gate.opened ?? idleness.waiting { gate.wait() }
            }
        let existing = folders.filter(FileTools.exists)
        return existing.isEmpty ? nil : Terrain(directories: existing)
    }
}
