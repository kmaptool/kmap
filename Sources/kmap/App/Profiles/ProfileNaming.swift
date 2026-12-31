import Foundation

/// The target of the typed name.
enum ProfileNaming {
    case fresh
    case copy(BuildProfile)
    case rename(BuildProfile)

    var prompt: String {
        switch self {
        case .fresh: t("name it")
        case .copy: t("copy as")
        case .rename: t("rename to")
        }
    }
}
