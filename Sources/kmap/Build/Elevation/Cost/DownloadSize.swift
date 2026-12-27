import Foundation

/// The size of some files together.
struct DownloadSize: Equatable {
    static let zero = DownloadSize(bytes: 0, isExact: true, asked: 0)

    let bytes: Int64
    /// Whether the size of every file was requested.
    let isExact: Bool
    /// Files with a known size.
    let asked: Int
}
