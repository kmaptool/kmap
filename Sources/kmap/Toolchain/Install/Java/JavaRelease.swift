import Foundation

struct JavaRelease: Equatable {
    let name: String
    let fileName: String
    let link: URL
    /// SHA-256.
    let checksum: String
    let bytes: Int
}
