import Foundation

struct CoarseScratch {
    var seen = Set<UInt64>()
    var corners: [UInt64] = []
    var held: [Int32: Int] = [:]
}
