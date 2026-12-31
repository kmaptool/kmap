import Foundation

struct StorageOverview {
    var cachedExtracts = 0
    var cachedBytes: Int64 = 0
    var cachedAny = false
    var builtMaps = 0
    var elevation = ElevationOverview()
}
