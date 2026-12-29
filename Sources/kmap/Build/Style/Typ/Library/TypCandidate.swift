import Foundation

/// A TYP found on the disks, to take into the library.
struct TypCandidate: Equatable, Identifiable, Sendable {
    let url: URL
    /// Whether the TYP is in a Garmin `.img`.
    let isEmbedded: Bool

    let familyID: Int
    let productID: Int
    let size: Int64

    /// The name of the file, or of the folder of the map for an embedded one.
    let name: String
    /// Distinguishes copies of 1 product.
    let location: String

    /// See `TypFingerprint`.
    var fingerprint: UInt64 = 0

    var id: String { "\(url.path)#\(familyID)" }
}
