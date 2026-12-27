import Foundation

enum ElementKind: Character, CaseIterable {
    case point = "P", line = "L", area = "A"

    init?(byte: UInt8) {
        switch byte {
        case 0: self = .point
        case 1: self = .line
        case 2: self = .area
        default: return nil
        }
    }

    var onMap: MapElementKind {
        switch self {
        case .point: return .point
        case .line: return .line
        case .area: return .polygon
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

    /// The length of a line, the ground of an area, in map units.
    func extent<Chain: RandomAccessCollection>(of chain: Chain) -> Double
    where Chain.Element == UInt64, Chain.Index == Int {
        switch self {
        case .point: return 0
        case .line: return GarminGrid.length(of: chain)
        case .area: return GarminGrid.area(of: chain)
        }
    }
}
