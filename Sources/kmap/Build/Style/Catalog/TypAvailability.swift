import Foundation

enum TypAvailability: Equatable {
    /// A `.txt`, which can be edited.
    case source
    /// A `.typ`, whose identity is readable.
    case binary
    /// A `.txt` that is not a TYP source.
    case unreadable
    case missing
    case none
}
