import Foundation

enum StyleOrigin: Equatable {
    case builtin
    case importedTYP(URL)  // a library file, paired with kmap's rule set
    case customDirectory(URL)

    var name: String {
        switch self {
        case .builtin: return "builtin"
        case .importedTYP: return "library"
        case .customDirectory: return "directory"
        }
    }

    /// The TYP or the folder of rules.
    var file: URL? {
        switch self {
        case .builtin: nil
        case .importedTYP(let url), .customDirectory(let url): url
        }
    }
}
