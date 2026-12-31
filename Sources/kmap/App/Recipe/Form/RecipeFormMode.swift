import Foundation

enum RecipeFormMode {
    case build
    case profile

    func has(_ field: RecipeField) -> Bool {
        switch field {
        case .profile, .familyID, .output, .build: self == .build
        case .save: self == .profile
        default: true
        }
    }
}
