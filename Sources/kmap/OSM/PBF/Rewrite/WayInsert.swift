import Foundation

/// A node to put into a segment of a way. By nodes, as the copy of the way in another extract may be
/// of another day.
struct WayInsert {
    /// The node that starts the segment.
    let anchor: Int64
    /// The node that ends it. Nil past the end of the way.
    let next: Int64?
    /// Which of the segments between these nodes, from 0: a way may repeat one.
    let occurrence: Int
    let place: InsertPlace
    let node: Int64

    /// - Parameter at: the index of the anchor in the way.
    init(_ node: Int64, at: Int, of refs: ArraySlice<Int64>, place: InsertPlace) {
        anchor = refs[at]
        next = refs[at...].dropFirst().first
        occurrence = Self.starts(from: anchor, to: next, in: refs).prefix { $0 < at }.count
        self.place = place
        self.node = node
    }

    /// The index of the anchor in a copy of the way. Nil where the copy has no such segment, or
    /// does not start with the anchor of a node that goes before it.
    func start(in refs: ArraySlice<Int64>) -> Int? {
        if place == .before { return refs.first == anchor ? refs.startIndex : nil }
        let starts = Self.starts(from: anchor, to: next, in: refs)
        return occurrence < starts.count ? starts[occurrence] : nil
    }

    private static func starts(from anchor: Int64, to next: Int64?, in refs: ArraySlice<Int64>) -> [Int] {
        refs.indices.filter { refs[$0] == anchor && refs[$0...].dropFirst().first == next }
    }
}
