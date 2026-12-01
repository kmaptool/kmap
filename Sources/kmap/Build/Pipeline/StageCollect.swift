import Foundation

/// Stage 6: moves the finished files into the output folder and writes the manifest.
extension BuildPipeline {
    // MARK: 6 - collect

    /// The folder for this build's files, and the lock that keeps a numbered one. The
    /// recipe's own folder is kept by the output lock; a numbered one may be the own
    /// folder of another build, whose lock then says so.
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

    func collect() async throws {
        set(.collect, .running, t("copying"))
        // An earlier build's files stay as they are, for the user to keep or remove.
        let claimed = claimedDestination()
        defer { withExtendedLifetime(claimed.lock) {} }
        let destinationDir = claimed.folder
        Paths.ensure(destinationDir)

        let buildRoot = workDirectory.appendingPathComponent("build", isDirectory: true)
        // In the packer's order, recorded by the compile stage. Only these: a group folder
        // an earlier build left in the work directory is not this map.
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
        // A folder left empty is not left at all.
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

        // The maps are in place by now: a record that will not write does not undo them.
        do {
            try writeManifest(to: destinationDir, outputs: written)
        } catch {
            log.warn("build-info.txt could not be written: \(ErrorWords.of(error))")
        }

        publish(written)
        cleanUp()
        set(.collect, .done, tn("%d file(s)", written.count))
    }

    /// Puts the finished outputs, files or folders, in their places, all or none: a set
    /// with a part new and the next old would show both maps on a receiver. Moved
    /// rather than copied where work area and output share a volume: these run to
    /// gigabytes.
    func place(_ outputs: [(source: URL, destination: URL)]) throws -> [Output] {
        // Under another name until whole, so a copy that fails midway leaves no part of
        // the new files under their names.
        var staged: [(source: URL, partial: URL, moved: Bool)] = []
        // A moved partial is the only copy of the new map: it goes back, or stays and is
        // said to.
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
        // A BaseCamp folder held open stays whole, with the new map not put in.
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

    /// The name an output wears on its way in; see `FileTools.replace`.
    static func partial(of output: URL) -> URL {
        output.deletingLastPathComponent().appendingPathComponent(output.lastPathComponent + ".partial")
    }

    /// Writes a Garmin Custom POI (`.gpi`) file beside the map, carrying every object with
    /// an OSM description; the map's own POI records have no description field.
    /// Best-effort: a failure warns and leaves the build successful.
    private func writeCustomPOIs(to directory: URL) async {
        // Every region of a joined map, not the first alone, as this build read them.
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
        // The same code page the map is built with, or the labels come out as `?`.
        gpi.codepage = recipe.codePage == CodePage.utf8 ? "utf8" : "cp\(recipe.codePage)"
        gpi.category = recipe.seriesName
        gpi.prefer = recipe.speaksRussian ? "ru" : "en"
        // Features hidden on the map are hidden here too.
        gpi.exclude = recipe.hidden.compactMap { HideableFeature.feature(id: $0)?.tag }.sorted()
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

    /// Writes a plain-text record of the settings this map was built with, next to the
    /// `.img` files.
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

    /// Removes this build's scratch directory, or marks it kept so no sweep takes it.
    /// Downloaded extracts and elevation tiles live in the cache and survive.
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
