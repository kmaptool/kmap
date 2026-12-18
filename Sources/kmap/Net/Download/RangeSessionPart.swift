import Foundation

/// A byte range of a download and its part file.
struct RangeSessionPart: Sendable {
    let index: Int
    let start: Int64
    let end: Int64  // inclusive
    let url: URL
    /// The size of the whole file, where known: a file of another size was replaced on the
    /// server.
    var total: Int64? = nil
    /// `Last-Modified` at the sizing, for a file replaced with one of the same size.
    var lastModified: String? = nil

    var length: Int64 { end - start + 1 }

    /// Bytes of the range already on disk.
    var written: Int64 { FileTools.size(of: url) }
}
