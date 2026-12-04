import Foundation

enum ZoomPlanEditRow: Equatable {
    case ladder
    case family(ZoomFamily)

    var key: String {
        switch self {
        case .ladder: return "#ladder"
        case .family(let f): return f.id
        }
    }
}
