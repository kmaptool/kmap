@testable import kmap

/// The dates of the edits, each beside the element that follows.
struct EditSink: OSMSink {
    static var readsEdits: Bool { true }

    var edits: [String: Int64?] = [:]
    private var edit: Int64?

    mutating func edited(_ seconds: Int64?) { edit = seconds }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        edits["n\(id)"] = .some(edit)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        edits["w\(id)"] = .some(edit)
    }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        edits["r\(id)"] = .some(edit)
    }
}
