import Foundation

enum StyleDetailRow {
    case kind(MapElementKind)
    case drawOrder

    static let all = MapElementKind.allCases.map(StyleDetailRow.kind) + [.drawOrder]

    var label: String {
        switch self {
        case .kind(.point): t("Points — the POI icons")
        case .kind(.line): t("Lines — roads, paths, contours, streams")
        case .kind(.polygon): t("Polygons — landcover fills and hatches")
        case .drawOrder: t("Draw order — which polygon is painted over which")
        }
    }
}
