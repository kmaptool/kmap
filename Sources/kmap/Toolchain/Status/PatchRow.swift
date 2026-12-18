import Foundation

struct PatchRow {
    let mkgmap: MkgmapJar
    let use: PatchUse
    /// By a jar in the settings, whether there is a patched one or not.
    let isOverridden: Bool
    let runtime: Int?
    let canCompile: Bool
    /// Of the last renewal.
    let failure: String?

    var status: ToolStatus {
        let isReady = shown.isCurrent && use != .passedOver
        return ToolStatus(
            id: .patch,
            name: t("mkgmap seam patch"),
            detail: t("experimental — removes tile seams and sets the order of overlapping areas"),
            isReady: isReady,
            path: isReady ? Paths.display(mkgmap.url) : nil,
            version: isReady ? t("applied (v%d)", shown.version) : nil,
            note: isReady ? nil : note,
            installable: canCompile,
            isOptional: true,
            isUnused: use == .overridden || use == .passedOver,
            removable: use != .absent
        )
    }

    /// One that is passed over is still the one to show.
    private var shown: PatchState {
        PatchedJar.state(of: use == .passedOver ? MkgmapPatch.jar : mkgmap.url)
    }

    private var note: String {
        if isOverridden { return t("builds use mkgmap.jar from the settings — clear that path to use the patch") }
        if !canCompile { return t("built here from source — install a full JDK first") }
        if use != .absent, let failure = failure?.split(separator: "\n").first {
            return t("rebuild failed: %@ — next attempt at the next start, or Enter here", String(failure))
        }
        if use == .passedOver {
            return shown.isTooNew(for: runtime)
                ? t("built for a newer Java — kmap rebuilds it at the next start or build")
                : t("does not run — kmap rebuilds it at the next start or build")
        }
        if shown.isPresent { return t("an older patch — kmap rebuilds it at the next start or build") }
        return t("without it tiles meet on a line and it shows")
    }
}
