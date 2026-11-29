import Foundation

/// The rows of the settings screen.
extension SettingsScreen {
    enum Field: Int, CaseIterable {
        case uiLanguage
        case output, work, connections, toolchainUpdates, heap, maxNodes, keepWork
        case mkgmapJar, javaBinary, clearCache, clearElevation

        var label: String {
            switch self {
            case .uiLanguage: return t("Language")
            case .output: return t("Output folder")
            case .work: return t("Work folder")
            case .connections: return t("Download streams")
            case .toolchainUpdates: return t("Data updates")
            case .heap: return t("Java heap")
            case .maxNodes: return t("Nodes per tile")
            case .keepWork: return t("Keep work files")
            case .mkgmapJar: return "mkgmap.jar"
            case .javaBinary: return "java"
            case .clearCache: return t("Cached extracts")
            case .clearElevation: return t("Cached elevation")
            }
        }

        /// Edited as text rather than chosen from a list.
        var isText: Bool {
            switch self {
            case .output, .work, .mkgmapJar, .javaBinary: return true
            default: return false
            }
        }

        /// What a file dialog looks for on this row's behalf.
        var wants: FilePicker.Wanted? {
            switch self {
            case .output, .work: return .directory
            case .mkgmapJar: return .file(extensions: ["jar"])
            case .javaBinary: return .file(extensions: [])
            default: return nil
            }
        }

        var help: String {
            switch self {
            case .uiLanguage: return t("the interface, not the map — labels are a build choice")
            case .output: return t("finished maps, each build in its own dated folder")
            case .work: return t("scratch space during a build; emptied when it finishes")
            case .connections: return t("parallel byte-range connections per download")
            case .toolchainUpdates:
                return t(
                    "how often a build asks whether the coastline and boundary"
                        + " packs have been republished"
                )
            case .heap: return t("memory handed to mkgmap; 0 means auto")
            case .maxNodes: return t("upper limit on one map tile; the default suits most machines")
            case .keepWork: return t("keep intermediate tiles and contours after a build")
            case .mkgmapJar, .javaBinary: return t("leave empty and kmap finds it on its own")
            case .clearCache: return t("downloaded .osm.pbf extracts kept for reuse")
            case .clearElevation: return t("downloaded elevation data; cleared, it is downloaded again")
            }
        }
    }
}
