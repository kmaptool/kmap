import Foundation

struct CompileFindings {
    /// Counted, not logged: elevation covers the outline, mkgmap the whole rectangle.
    var missingElevation: Set<String> = []
    var overflowed = false
    var denseTiles: [Int] = []
    var outOfMemory = false
    /// Printed after the last tile, only when no map failed.
    var finishedCleanly = false
}
