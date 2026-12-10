import Foundation

enum ElementKind: Character {
    case point = "P", line = "L", area = "A"

    init?(byte: UInt8) {
        switch byte {
        case 0: self = .point
        case 1: self = .line
        case 2: self = .area
        default: return nil
        }
    }

    /// Its byte in a dump, and its place in a key.
    var slot: Int {
        switch self {
        case .point: return 0
        case .line: return 1
        case .area: return 2
        }
    }
}
