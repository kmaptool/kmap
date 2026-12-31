import Foundation

enum RecipeFormOutcome {
    case none
    case route(Route)
    case commit
    case profileChosen(BuildProfile)
}
