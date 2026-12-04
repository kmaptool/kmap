import Foundation

struct PaletteLine {
    let code: Int
    /// Of the whole stroke in pixels, casing included.
    let width: Int
    let day: String
    /// Nil for a line of 1 colour.
    let casing: String?
    let name: String
}
