import Foundation

enum StageID: String, CaseIterable {
    case preflight, dataUpdate, download, elevation, elevationBuild, split,
        compile, collect

    var runsBeside: Bool {
        switch self {
        case .elevation, .elevationBuild: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .preflight: return t("Check tools and disk")
        case .dataUpdate: return t("Update tools")
        case .download: return t("Download OSM extract")
        case .elevation: return t("Download elevation")
        case .elevationBuild: return t("Contours and DEM")
        case .split: return t("Split into tiles")
        case .compile: return t("Compile map")
        case .collect: return t("Write output")
        }
    }
}
