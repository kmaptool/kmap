import Foundation

extension BuildPipeline {
    func collect() async throws {
        set(.collect, .running, t("copying"))
        // Files of an earlier build stay.
        let claimed = claimedDestination()
        defer { withExtendedLifetime(claimed.lock) {} }
        let destinationDir = claimed.folder
        Paths.ensure(destinationDir)

        let buildRoot = workDirectory.appendingPathComponent("build", isDirectory: true)
        // As the packer had them. A folder of an earlier build in the work directory is not this
        // map.
        let groups = outputGroups.map { buildRoot.appendingPathComponent($0, isDirectory: true) }

        let parts =
            groups
            .filter { FileTools.exists($0.appendingPathComponent("gmapsupp.img")) }

        let gmap = gmapBundle
        var outputs: [(source: URL, destination: URL)] = parts.enumerated().map { ordinal, group in
            let name = recipe.fileName(ordinal: ordinal + 1, of: parts.count)
            return (group.appendingPathComponent("gmapsupp.img"), destinationDir.appendingPathComponent(name))
        }
        if let gmap {
            outputs.append((gmap, destinationDir.appendingPathComponent(recipe.gmapName, isDirectory: true)))
        }
        // A failed build leaves no empty folder.
        func leaveNoEmptyFolder() {
            if FileTools.isEmptyFolder(destinationDir) { FileTools.removeIfPresent(destinationDir) }
        }
        let written: [Output]
        do {
            written = try place(outputs)
        } catch {
            leaveNoEmptyFolder()
            throw error
        }
        if gmap != nil {
            log.append(
                "BaseCamp tells maps apart by family id: another kmap map installed with id"
                    + " \(recipe.familyID) replaces this one there"
            )
        }

        guard !written.isEmpty else {
            leaveNoEmptyFolder()
            throw BuildError.noOutput(recipe.areaSlug)
        }

        if recipe.customPOIs { await writeCustomPOIs(to: destinationDir) }

        // The maps are in place, and a record that will not write does not undo them.
        do {
            try writeManifest(to: destinationDir, outputs: written)
        } catch {
            log.warn("build-info.txt could not be written: \(ErrorWords.of(error))")
        }

        publish(written)
        cleanUp()
        set(.collect, .done, tn("%d file(s)", written.count))
    }

    /// All or none, or a receiver would show parts of 2 maps. Moved where the volumes are the
    /// same, as these are gigabytes.
    func place(_ outputs: [(source: URL, destination: URL)]) throws -> [Output] {
        // Under another name until whole.
        var staged: [(source: URL, partial: URL, moved: Bool)] = []
        // A moved partial is the only copy of the new map.
        func unstage() {
            for item in staged {
                guard item.moved else {
                    FileTools.removeIfPresent(item.partial)
                    continue
                }
                if (try? FileTools.move(item.partial, to: item.source)) == nil, FileTools.exists(item.partial) {
                    log.warn("the new map stays in \(Paths.display(item.partial))")
                }
            }
        }
        for output in outputs {
            let partial = Self.partial(of: output.destination)
            FileTools.removeIfPresent(partial)
            do {
                try FileTools.move(output.source, to: partial)
                staged.append((output.source, partial, true))
            } catch {
                FileTools.removeIfPresent(partial)
                do {
                    try FileTools.copy(output.source, to: partial)
                    staged.append((output.source, partial, false))
                } catch {
                    FileTools.removeIfPresent(partial)
                    unstage()
                    throw error
                }
            }
        }
        // A BaseCamp folder held open stays whole.
        do {
            try FileTools.replace(zip(outputs, staged).map { ($0.destination, $1.partial) })
        } catch {
            unstage()
            throw error
        }
        return outputs.map { output in
            let destination = output.destination
            let size = FileTools.treeSize(of: destination)
            log.ok("→ \(Paths.display(destination))  \(Fmt.bytes(size))")
            return Output(name: destination.lastPathComponent, url: destination, size: size)
        }
    }

    /// See `FileTools.replace`.
    static func partial(of output: URL) -> URL {
        output.deletingLastPathComponent().appendingPathComponent(output.lastPathComponent + ".partial")
    }

    /// With the lock of a numbered folder, which may be another build's own.
    private func claimedDestination() -> (folder: URL, lock: HeldLock?) {
        var lock: HeldLock?
        let folder = recipe.freeDestination { candidate in
            guard BuildRecipe.isFree(candidate) else { return true }
            guard candidate != recipe.destinationDirectory else { return false }
            lock = HeldLock(trying: Self.lock(Self.outputLockPrefix, for: candidate))
            return lock == nil
        }
        return (folder, lock)
    }

    /// Every object with an OSM description, for which the map has no field. A failure only warns.
    private func writeCustomPOIs(to directory: URL) async {
        // As this build read them.
        let extracts = recipe.regions.map { region in
            let cached = Paths.cachedExtract(forRegion: region.id)
            let pinned = pinnedExtract(cached)
            return FileTools.exists(pinned) ? pinned : cached
        }
        .filter(FileTools.exists)
        guard !extracts.isEmpty else { return }
        let destination = directory.appendingPathComponent("\(recipe.areaSlug).gpi")

        log.step("writing custom POIs with descriptions")
        var gpi = MakeGPI(sources: extracts, destination: destination)
        // Otherwise the labels come out as `?`.
        gpi.codepage = recipe.codePage == CodePage.utf8 ? "utf8" : "cp\(recipe.codePage)"
        gpi.category = recipe.seriesName
        gpi.prefer = recipe.speaksRussian ? "ru" : "en"
        gpi.exclude = recipe.hidden.compactMap { HideableFeatures.feature(id: $0)?.tag }.sorted()
        gpi.shouldStop = stopAsked

        do {
            let report = try gpi.run()
            log.append(
                "\(report.written) described POI(s): \(report.fromNodes) from nodes,"
                    + " \(report.fromAreas) from areas, \(report.uninformative) dropped"
                    + " as uninformative"
            )
            log.ok("→ \(Paths.display(destination))  \(Fmt.bytes(FileTools.size(of: destination)))")
        } catch is CancellationError {
            log.warn("custom POIs left out: the build was stopped once its maps were in place")
        } catch {
            log.warn("custom POIs could not be written: \(error)")
        }
    }

    /// The settings this map was built with.
    private func writeManifest(to directory: URL, outputs: [Output]) throws {
        var lines: [String] = [
            "name          \(recipe.deviceTitle)",
            "region        \(recipe.mapName)  [\(recipe.regions.map(\.id).joined(separator: ", "))]",
            "bounds        \(recipe.coverage.display)",
            "built         \(Fmt.timestamp(recipe.startedOn))",
            "style         \(recipe.style.name)",
            "family id     \(recipe.familyID)   (tile ids from \(recipe.mapIDBase))",
            "version       \(recipe.productVersionLabel)   (the build month)",
            "code page     \(recipe.codePage)",
            "levels        \(recipe.levels.levels)",
            "overview      \(recipe.levels.overviewLevels)",
            "contours      \(recipe.contours ? "\(recipe.contourInterval) m" : "off")",
            "DEM layer     \(recipe.demLayer ? "on" : "off")",
            "summits       \(recipe.demLayer && recipe.fixSummits ? "lifted to OSM heights" : "as measured")",
            "elevation     \(recipe.needsElevationData ? recipe.demSources : "—")",
            "routable      \(recipe.routable)",
            "search index  \(recipe.searchIndex)",
            "house numbers \(recipe.writesHouseNumbers ? "on — address search" : "off")",
            "descriptions  \(recipe.descriptions == .off ? "off" : recipe.descriptions.label)",
            "custom POIs   \(recipe.customPOIs ? "on" : "off")",
            "format        \(recipe.format.rawValue)",
            "files"
        ]
        for output in outputs {
            lines.append("              \(output.name)  \(Fmt.bytes(output.size))")
        }
        if let typ = recipe.style.typURL {
            lines.append("TYP           \(typ.path)")
        }
        lines.append("")
        if recipe.format.writesCardFiles {
            lines.append("Copy the .img files to the Garmin folder on the device or its SD card.")
        }
        if recipe.format.writesGmap {
            lines.append(
                "Put the .gmap folder where BaseCamp looks for installed maps and start it again:"
                    + " ~/Library/Application Support/Garmin/Maps on macOS (or open the folder"
                    + " with Garmin MapManager), %ProgramData%\\Garmin\\Maps on Windows."
                    + " No device is needed."
            )
        }
        try FileTools.write(lines.joined(separator: "\n"), to: directory.appendingPathComponent("build-info.txt"))
    }

    /// Or marks the folder as kept, so no sweep takes it.
    private func cleanUp() {
        guard !settings.settings.keepWorkFiles else {
            try? FileTools.write("", to: workDirectory.appendingPathComponent(Self.keptMarker))
            log.append("work files kept in \(Paths.display(workDirectory))")
            return
        }
        let freed = FileTools.treeSize(of: workDirectory)
        FileTools.removeIfPresent(workDirectory)
        log.ok("cleaned up work files\(freed > 0 ? " · freed \(Fmt.bytes(freed))" : "")")
    }
}
