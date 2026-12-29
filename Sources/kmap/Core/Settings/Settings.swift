import Foundation

/// The settings of kmap. The choices of a build are in a profile, see `BuildChoices`.
struct Settings: Codable {
    static let `default` = Settings()

    var outputDirectory: String = Paths.defaultOutput.path
    /// For unfinished downloads, tiles and contours. Cleared after a build, unless `keepWorkFiles` is set.
    var workDirectory: String = Paths.work.path
    /// Empty to search for it, as for `javaBinary`.
    var mkgmapJar: String = ""
    var javaBinary: String = ""
    var downloadConnections: Int = 4
    /// 0 for a part of the memory. See `resolvedHeapGB`.
    var javaHeapGB: Int = 0
    /// The size of a tile. mkgmap compiles 1 tile per core, so smaller tiles make a build shorter,
    /// with more tile borders. The format allows 16 777 215 bytes of map elements in a tile.
    var maxNodesPerTile: Int = 1_200_000
    var keepWorkFiles: Bool = false

    /// The interval of the update checks of the data packs. The boundaries are 2.5 GB, published
    /// weekly.
    var toolchainUpdates: ToolchainUpdates = .monthly
    /// The last check of each data pack.
    var dataChecked: [String: Date] = [:]

    /// Of the interface, not of the map labels. Empty before the first run, which takes that of the
    /// system.
    var uiLanguage: String = ""

    /// Not sorted. See `ProfileStore`.
    var profiles: [BuildProfile] = []
    var lastProfileID: String = ""

    /// Without the built-in ones. See `ZoomPlanStore`.
    var zoomPlans: [ZoomPlan] = []

    /// For a new profile.
    var defaultStyleID: String = "osm-carto"

    /// By the regions of a map. See `FamilyIDs`.
    var familyIDs: [String: Int] = [:]
    /// The reserved id that a map had before, until a build has reported the change.
    var movedFamilyIDs: [String: Int] = [:]

    /// `javaHeapGB`, or half of the memory for kmap, up to 24 GB.
    var resolvedHeapGB: Int {
        javaHeapGB > 0 ? javaHeapGB : max(2, min(24, MachineMemory.gigabytes / 2))
    }

    var outputURL: URL { PathText.expand(outputDirectory) }
    var workURL: URL { workDirectory.isEmpty ? Paths.work : PathText.expand(workDirectory) }
}
