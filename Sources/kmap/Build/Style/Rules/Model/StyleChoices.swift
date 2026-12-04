import Foundation

struct StyleChoices {
    var descriptions: BuildRecipe.DescriptionCarrier = .off
    var hidden: Set<String> = []
    var zoom: (plan: ZoomPlan, levels: LevelsProfile) = (.asMeasured, .smooth)
    var cyrillic = false
}
