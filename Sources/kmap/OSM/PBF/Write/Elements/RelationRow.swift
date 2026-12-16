import Foundation

struct RelationRow: TaggedRow {
    let id: Int64
    /// In the members of the run.
    let memberEnd: Int32
    let tagEnd: Int32
}
