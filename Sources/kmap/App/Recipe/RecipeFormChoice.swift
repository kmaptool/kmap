import Foundation

struct RecipeFormChoice {
    let options: [String]
    let current: Int
    /// False for an inert row, as the interval without contours.
    var listable = true
    let choose: (Int) -> RecipeFormOutcome
}
