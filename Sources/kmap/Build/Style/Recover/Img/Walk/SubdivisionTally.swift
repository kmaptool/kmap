import Foundation

struct SubdivisionTally: Sendable {
    let box: BBox
    var codes: [Int: Int]
}
