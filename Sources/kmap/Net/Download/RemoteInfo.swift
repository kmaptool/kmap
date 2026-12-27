import Foundation

/// What a server reports of a file.
struct RemoteInfo {
    let finalURL: URL
    let size: Int64
    var ranges: RangeSupport
    let lastModified: String?
}
