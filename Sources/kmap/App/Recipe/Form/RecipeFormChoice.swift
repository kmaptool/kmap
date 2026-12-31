import Foundation

/// The options of a row, for the arrows and for the open list.
struct RecipeFormChoice {
    let options: [String]
    /// Nil for an unlisted value, as in a profile edited by hand.
    let current: Int?
    let choose: (Int) -> RecipeFormOutcome
}
