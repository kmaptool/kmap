import Foundation

struct LocalTestMapSuggestion: Decodable {
    let path: String
    /// The region that must be offered first. Empty where any answer will do and
    /// only `never` is being tested.
    let first: String
    /// Regions that must not be offered at all.
    let never: [String]
}
