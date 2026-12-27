import Foundation

struct GPIReport {
    var fromNodes = 0
    var fromAreas = 0
    var uninformative = 0
    /// Left out as hidden on the map.
    var hidden = 0
    var bytes = 0

    var written: Int { fromNodes + fromAreas }
}
