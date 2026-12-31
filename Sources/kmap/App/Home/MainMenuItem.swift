import Foundation

struct MainMenuItem {
    /// Made for every frame, for a change of the language.
    static var all: [MainMenuItem] { [newMap, library, styles, profiles, zoomPlans, toolchain, settings] }

    private static var newMap: MainMenuItem {
        MainMenuItem(
            key: "1",
            label: t("New map"),
            note: t("build a map"),
            about: t(
                "Pick a region, choose what goes into the map, and press Build."
                    + " kmap downloads the data, draws contour lines and shaded relief,"
                    + " and writes an .img file ready for the device."
            ),
            open: { RegionPickerScreen() }
        )
    }

    private static var library: MainMenuItem {
        MainMenuItem(
            key: "2",
            label: t("Library"),
            note: t("maps you have already built"),
            about: t(
                "Every map you have built, with its size and date. From here a map"
                    + " can be shown in the file manager, ready to copy to the device, or"
                    + " deleted when it is no longer needed."
            ),
            open: { LibraryScreen() }
        )
    }

    private static var styles: MainMenuItem {
        MainMenuItem(
            key: "3",
            label: t("Styles"),
            note: t("how the map looks — TYP files"),
            about: t(
                "A style decides how the map looks on the screen: colours, fills,"
                    + " icons. Styles can be edited here or taken from another Garmin map."
                    + " Without one the device draws the map in its own default colours."
            ),
            open: { StyleListScreen() }
        )
    }

    private static var profiles: MainMenuItem {
        MainMenuItem(
            key: "4",
            label: t("Profiles"),
            note: t("your saved build settings"),
            about: t(
                "A profile is a saved set of build settings — one per device, or one"
                    + " per kind of map. Picking a profile fills the whole New map form in"
                    + " one step. The region is chosen each time and is not part of it."
            ),
            open: { ProfilesScreen() }
        )
    }

    private static var zoomPlans: MainMenuItem {
        MainMenuItem(
            key: "5",
            label: t("Zoom plans"),
            note: t("what appears at which zoom"),
            about: t(
                "A zoom plan sets the zoom level where each kind of feature appears"
                    + " on the device: trails, roads, woodland and so on. The plans that"
                    + " come with kmap are a good starting point; copy one to adjust it."
            ),
            open: { ZoomPlansScreen() }
        )
    }

    private static var toolchain: MainMenuItem {
        MainMenuItem(
            key: "6",
            label: t("Toolchain"),
            note: t("mkgmap, the seam patch, elevation data"),
            about: t(
                "The external programs a build needs: Java, mkgmap and the"
                    + " optional data packs. kmap installs most of this itself and shows"
                    + " the exact command for the rest."
            ),
            open: { ToolchainScreen() }
        )
    }

    private static var settings: MainMenuItem {
        MainMenuItem(
            key: "7",
            label: t("Settings"),
            note: t("paths, memory, connections"),
            about: t("Folders, memory, download connections, and the language of these screens."),
            open: { SettingsScreen() }
        )
    }

    let key: String
    let label: String
    let note: String
    let about: String
    let open: @MainActor () -> Screen
}
