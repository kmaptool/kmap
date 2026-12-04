import Foundation

/// The same number means different things in each.
enum MapElementKind: String, CaseIterable, Equatable {
    case point, line, polygon

    var ruleFile: String {
        switch self {
        case .point: return "points"
        case .line: return "lines"
        case .polygon: return "polygons"
        }
    }

    /// Not `rawValue + "s"`: the raw value is a token of a format.
    var plural: String {
        switch self {
        case .point: return t("points")
        case .line: return t("lines")
        case .polygon: return t("polygons")
        }
    }

    var typSection: String {
        switch self {
        case .point: return "[_point]"
        case .line: return "[_line]"
        case .polygon: return "[_polygon]"
        }
    }
}
