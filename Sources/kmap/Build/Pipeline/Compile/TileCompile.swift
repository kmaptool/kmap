import Foundation

struct TileCompile: BuildStep {
    let context: BuildContext
    let relief: Relief
    let launcher: MkgmapLauncher
    let tiles: TileSet
    let outputDir: URL
    let warm: WarmStartPlan
    let logging: [String]

    private var images: [URL] { tiles.tiles.map { outputDir.appendingPathComponent("\($0.mapID).img") } }

    func run(_ options: [String]) async throws {
        let arguments =
            launcher.java.command(
                warm.options + logging
                    + ["-Xmx\(recipe.heapGB)g", "-jar", launcher.jar.path]
            ) + options
        log.step("compiling \(tiles.tiles.count) tile(s)")
        log.debug("mkgmap " + options.joined(separator: " "), stage: StageID.compile.rawValue)
        board.detail(.compile, t("starting"), fraction: 0)

        let output = CompileOutput()
        do {
            try await runMkgmap(arguments, output)
        } catch {
            WarmStartFiles.discard(warm)
            throw error
        }
        await WarmStart(context: context, launcher: launcher).keep(warm)
        tell(of: output.findings.missingElevation)
    }

    /// The fetch has reported the cells of the map, except those that may be sea.
    private func tell(of cells: Set<String>) {
        let unsure = relief.unsure.withLock { $0 }.map(\.name).filter(cells.contains)
        if !unsure.isEmpty { log.warn(UnreachedCells.unpublished(unsure.sorted())) }
        let missing = cells.subtracting(relief.ground.cells.map(\.name))
        if !missing.isEmpty {
            log.append(
                tn(
                    "%d elevation cell(s) beyond the region's outline have no data —"
                        + " the relief there reads as sea level, and so does the map",
                    missing.count
                )
            )
        }
    }

    /// An overflowing tile fails with the ids to cut finer.
    private func runMkgmap(_ arguments: [String], _ output: CompileOutput) async throws {
        let dense = { BuildError.tileTooDense(tiles.nodeCap, failed: output.findings.denseTiles) }
        MkgmapFiles.clear(in: outputDir)
        defer { MkgmapFiles.clear(in: outputDir) }
        let watcher = watch()
        defer { watcher.cancel() }
        do {
            _ = try await timings.measure(.compile, "mkgmap") {
                try await control.makeRunner().run(launcher.java.path, arguments, cwd: outputDir) { line in
                    if output.take(line) { log.output(line, stage: StageID.compile.rawValue) }
                }
            }
        } catch {
            if output.findings.overflowed { throw dense() }
            if output.findings.outOfMemory { throw BuildError.javaOutOfMemory(recipe.heapGB) }
            guard onlyTheRecordingFailed(error, output) else { throw error }
            WarmStartFiles.refuse(warm)
            WarmStartFiles.discard(warm)
            log.warn("mkgmap wrote every tile, but its JVM could not keep the warm start it recorded")
        }
        if output.findings.overflowed { throw dense() }
    }

    /// A recording JVM writes on exit, so only the exit may have failed. The finish line is needed
    /// too: a tile's image exists once begun.
    private func onlyTheRecordingFailed(_ error: Error, _ output: CompileOutput) -> Bool {
        guard warm.recording != nil, case ProcessRunError.failed = error else { return false }
        return output.findings.finishedCleanly && images.allSatisfy { ImgContainer.isWhole($0) }
    }

    private func watch() -> Task<Void, Never> {
        let (board, images, outputDir) = (board, images, outputDir)
        let overview = board.report(.compile).part(CompilePart.overview, of: CompilePart.course)
        let whole = Double(max(1, images.count))
        let mentions = Double(max(1, MkgmapFiles.expectedMentions(of: images)))
        return Task {
            while !Task.isCancelled {
                let done = images.filter { FileTools.exists($0) }.count
                board.detail(
                    .compile,
                    t("tiles built: %d/%d", done, images.count),
                    fraction: CompilePart.course.position(.tiles, at: Double(done) / whole)
                )
                // The overview starts after the last tile.
                let named = MkgmapFiles.packedCount(in: outputDir)
                if named > 0 { overview(Double(named) / mentions) }
                try? await Task.sleep(nanoseconds: StageBoard.watchTick)
            }
        }
    }
}
