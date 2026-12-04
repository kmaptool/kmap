import Foundation

struct SubstitutionEntry: Equatable {
    let file: String
    let old: [String]
    let new: [String]
}
