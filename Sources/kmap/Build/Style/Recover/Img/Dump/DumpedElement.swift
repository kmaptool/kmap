import Foundation

struct DumpedElement: Sendable {
    let kind: ElementKind
    let type: Int
    let from: Int32
    let count: Int32

    /// The length of a line, the ground of an area, in map units.
    func extent(of chain: ArraySlice<UInt64>) -> Double { kind.extent(of: chain) }

    /// The part of 1 of the ways that it joins, in whole units: a sum is exact in any order.
    func extent(of chain: ArraySlice<UInt64>, share: Int, of whole: Int) -> Double {
        let extent = extent(of: chain)
        return share == whole ? extent : (extent * Double(share) / Double(whole)).rounded()
    }
}
