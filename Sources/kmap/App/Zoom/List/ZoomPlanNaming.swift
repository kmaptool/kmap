import Foundation

/// The target of the typed name.
enum ZoomPlanNaming {
    case copy(ZoomPlan)
    case rename(ZoomPlan)

    var prompt: String {
        switch self {
        case .copy: t("name for the copy")
        case .rename: t("new name")
        }
    }
}
