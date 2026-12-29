import Foundation

struct StyleChoices {
    var descriptions: DescriptionCarrier = .off
    var hidden: Set<String> = []
    var zoom: (plan: ZoomPlan, levels: LevelsProfile) = (.asMeasured, .smooth)
    var cyrillic = false
}
