import Foundation

struct BurnPeaksReport {
    var peaks = 0
    /// Summits with at least 1 cell raised, and the number of those cells.
    var raised = 0
    var cells = 0
    var already = 0
    var rejected: [(name: String, ele: Double, terrain: Int?, why: String)] = []
    /// Summits on a tile this run does not write.
    var outside = 0
    /// Tiles that do not read. Their summits are left out.
    var unread: [DegreeCell: Error] = [:]
    /// The names of the files.
    var written: [String] = []
    /// The rise of the own cell of each summit.
    var gains: [Int] = []

    /// In the order of the names.
    var troubles: [Error] { unread.sorted { $0.key.name < $1.key.name }.map(\.value) }
}
