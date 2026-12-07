import Foundation

/// Put aside and back meanwhile, a copy has another stamp.
struct ExtractIdentity: Equatable, Sendable {
    let size: Int64
    let modified: Date?
    let stamp: Data?
}
