import Foundation

enum TypAvailability: Equatable {
    /// A `.txt`, which can be edited.
    case source
    /// A `.typ`, of which kmap reads the identity.
    case binary
    case none
}
