import Foundation

protocol TaggedRow: Sendable {
    /// In the tags of the run.
    var tagEnd: Int32 { get }
}
