import Foundation

enum ProfileNaming {
    case fresh
    case copy(BuildProfile)
    case rename(String)
}
