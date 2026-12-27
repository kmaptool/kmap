import Foundation

enum HGTTrouble: Error, CustomStringConvertible, LocalizedError {
    case noData(DegreeCell)

    var description: String {
        switch self {
        case .noData(let cell): "no elevation data covering \(cell.name)"
        }
    }
}
