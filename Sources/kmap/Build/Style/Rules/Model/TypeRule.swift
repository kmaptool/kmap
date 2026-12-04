import Foundation

struct TypeRule: Equatable {
    let condition: String
    /// What follows the code inside the brackets, such as `resolution 24 continue`.
    let tail: String
    /// Verbatim, as a reassignment replaces exactly this text.
    let raw: String
}
