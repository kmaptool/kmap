import Foundation

/// The render loop reads `snapshot()` and never waits for the work.
final class BuildPipeline: Sendable {
    let context: BuildContext
    private let state = Locked(BuildPipelineState())

    init(recipe: BuildRecipe, settings: SettingsStore, toolchain: Toolchain, showing: LogSeverity = .info) {
        Paths.ensure(Paths.logs)
        let logFile = Paths.logs.appendingPathComponent("\(recipe.areaSlug)-\(Int(Date().timeIntervalSince1970)).log")
        context = BuildContext(
            recipe: recipe,
            settings: settings,
            toolchain: toolchain,
            log: Log(mirrorTo: logFile, showing: showing)
        )
    }

    var recipe: BuildRecipe { context.recipe }
    var log: Log { context.log }

    func start() {
        state.withLock { run in
            guard run.task == nil else { return }
            run.startedAt = Date()
            run.task = Task.detached(priority: .userInitiated) { [weak self] in await self?.run() }
        }
    }

    /// A build that has ended keeps its result.
    func cancel() {
        let task: Task<Void, Never>? = state.withLock { run in
            guard !run.finished else { return nil }
            log.warn("cancelling…")
            context.control.cancel()
            return run.task
        }
        task?.cancel()
    }

    func snapshot() -> BuildSnapshot {
        let run = state.withLock { $0 }
        var made = BuildSnapshot(
            stages: context.board.stages,
            finished: run.finished,
            failure: run.failure,
            cancelled: context.control.wasCancelled,
            outputs: run.outputs,
            startedAt: run.startedAt,
            finishedAt: run.finishedAt
        )
        made.overallFloor = context.board.highWater(raisedTo: made.rawOverall)
        return made
    }

    func run() async {
        let locks = BuildLocks(context), work = WorkFolder(context)
        let elevation = ElevationRun(context), map = MapBuild(context, elevation: elevation)
        var failure: Error?
        do {
            try await locks.take()
            let outputs = try await build(map, elevation, in: work)
            state.withLock { $0.outputs = outputs }
        } catch {
            failure = error
            // It may still write into the work folder the next build takes.
            await elevation.settle(puttingStagesBack: false)
        }
        // A folder this build did not make is an earlier build's.
        if work.isMade { ExtractPins(workDirectory: recipe.workDirectory).release() }
        if failure != nil, work.isMade { work.leave() }
        // Whoever waits for the end may build again at once.
        locks.release()
        finish(error: failure)
    }

    private func build(_ map: MapBuild, _ elevation: ElevationRun, in work: WorkFolder) async throws -> [BuildOutput] {
        let control = context.control
        let packs = BuildDataPacks.wanted(by: recipe)
        let updates = try await PreflightStage(context: context, work: work, packs: packs).run()
        try control.stopIfCancelled()
        try await DataPackStage(context: context, packs: packs).run(updates)
        try control.stopIfCancelled()
        // Restores a copy a killed run put aside.
        for region in recipe.regions { SuspectExtract.settle(besides: Paths.cachedExtract(forRegion: region.id)) }
        let extracts = try await DownloadStage(context: context).run()
        try control.stopIfCancelled()
        let compiled = try await compiled(map, elevation, from: extracts)
        try control.stopIfCancelled()
        return try CollectStage(context: context, work: work).run(compiled)
    }

    private func compiled(_ map: MapBuild, _ elevation: ElevationRun, from extracts: [URL]) async throws -> CompiledMap
    {
        do {
            return try await map.run(extracts)
        } catch  where ExtractRepair.isDamage(error) {
            // Or it writes the stages of the next run.
            await elevation.settle(puttingStagesBack: true)
            guard let fetched = try await ExtractRepair(context: context).refetch(among: extracts) else { throw error }
            try context.control.stopIfCancelled()
            return try await map.run(fetched)
        }
    }

    private func finish(error: Error?) {
        let failure = BuildEnd(context: context).close(error: error)
        state.withLock { run in
            // Nor one that came while the end was written.
            if error == nil { context.control.forgetCancel() }
            run.finishedAt = Date()
            run.failure = failure
            // Last, so a watcher of the end finds every stage and line.
            run.finished = true
        }
    }
}
