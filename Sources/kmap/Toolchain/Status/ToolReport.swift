struct ToolReport {
    let toolchain: Toolchain
    let installs = Installability.detect()

    private var seaRow: ToolStatus {
        packRow(
            .sea,
            name: t("coastline data"),
            detail: t("correct sea and shorelines (optional, 344 MB)"),
            missingNote: t(
                "without it, coastlines are derived from the extract and can flood inland at low zoom"
            )
        )
    }

    private var boundsRow: ToolStatus {
        packRow(
            .bounds,
            name: t("boundary data"),
            detail: t("city/region for address search (optional, 2.5 GB)"),
            missingNote: t("without it, the city and region on an address are a best guess")
        )
    }

    private var archiverRow: ToolStatus {
        ToolStatus(
            id: .unzip,
            name: Platform.current.usesWindowsPaths ? "tar" : "unzip",
            detail: t("unpacks everything else on this page"),
            isReady: false,
            note: Archive.missingNote(),
            installable: installs.canInstall(.unzip)
        )
    }

    func rows() -> [ToolStatus] {
        let java = toolchain.findJava()
        let kit = java == nil ? nil : toolchain.findJavaKit()
        let mkgmap = toolchain.findMkgmap()
        let patch = mkgmap.map {
            PatchRow(
                mkgmap: $0,
                use: toolchain.patchUse,
                isOverridden: toolchain.patchIsOverridden,
                runtime: java?.major,
                canCompile: kit != nil,
                failure: PatchRenewal.shared.failure
            )
        }
        return [javaRow(java, kit), mkgmapRow(mkgmap, java)]
            + (patch.map { [$0.status] } ?? [])
            + [seaRow, boundsRow]
            + (Archive.isAvailable ? [] : [archiverRow])
    }

    /// Ready without a compiler, which only the patch needs. The install is still offered.
    private func javaRow(_ java: JavaRuntime?, _ kit: JavaRuntime?) -> ToolStatus {
        let canProvide = kit == nil && installs.canProvide(.java)
        return ToolStatus(
            id: .java,
            name: t("Java runtime"),
            detail: t("runs mkgmap"),
            isReady: java != nil,
            path: java?.path,
            version: java?.version,
            note: javaNote(java, kit),
            installable: canProvide,
            moreToInstall: java != nil && canProvide
        )
    }

    private func mkgmapRow(_ mkgmap: MkgmapJar?, _ java: JavaRuntime?) -> ToolStatus {
        ToolStatus(
            id: .mkgmap,
            name: "mkgmap",
            detail: t("compiles OSM data into Garmin .img"),
            isReady: mkgmap != nil,
            path: mkgmap.map { PathText.display($0.url) },
            version: mkgmap?.version,
            note: mkgmapNote(mkgmap, java),
            installable: java != nil
        )
    }

    private func javaNote(_ java: JavaRuntime?, _ kit: JavaRuntime?) -> String? {
        let configured = toolchain.javaSearch.configured
        let refused = !configured.isEmpty && java?.path != configured
        let refusal = t("java from the settings does not work — not used")
        // Without another Java the note also has the way to get one.
        if java == nil { return refused ? refusal + "; " + installs.note(.java) : installs.note(.java) }
        if refused { return refusal }
        return kit == nil ? t("a runtime without javac — only the seam patch needs more") : nil
    }

    private func mkgmapNote(_ mkgmap: MkgmapJar?, _ java: JavaRuntime?) -> String? {
        if java == nil { return t("needs Java first") }
        guard let configured = toolchain.mkgmapSearch.configured, mkgmap?.url != configured else { return nil }
        return t("mkgmap.jar from the settings does not work — not used")
    }

    private func packRow(_ pack: DataPack, name: String, detail: String, missingNote: String) -> ToolStatus {
        let isReady = pack.isInstalled
        return ToolStatus(
            id: pack.id,
            name: name,
            detail: detail,
            isReady: isReady,
            path: isReady ? PathText.display(pack.file) : nil,
            version: isReady ? Fmt.bytes(FileTools.size(of: pack.target)) : nil,
            note: isReady ? nil : missingNote,
            installable: true,
            isOptional: true
        )
    }
}
