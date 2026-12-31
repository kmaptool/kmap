import Foundation

enum ZoomPlanEditRow {
    case ladder
    case family(ZoomFamily)

    static let all = [ladder] + ZoomFamily.all.map(ZoomPlanEditRow.family)
}
