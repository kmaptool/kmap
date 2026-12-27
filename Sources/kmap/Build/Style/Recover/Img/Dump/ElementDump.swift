import Foundation

/// 1 flat table, as a country holds tens of millions of elements.
struct ElementDump: Sendable {
    var elements: [DumpedElement] = []
    var cells: [UInt64] = []
    /// Each element's resolution, kept apart so the binary dump keeps its shape.
    var resolutions: [Int16] = []
    var count: Int { elements.count }
    var levels: ZoomSet { ZoomSet(resolutions.lazy.map(Int.init)) }

    func resolution(_ at: Int) -> Int? {
        at < resolutions.count ? Int(resolutions[at]) : nil
    }

    func chain(_ at: Int) -> ArraySlice<UInt64> {
        let element = elements[at]
        return cells[Int(element.from)..<Int(element.from + element.count)]
    }
}
