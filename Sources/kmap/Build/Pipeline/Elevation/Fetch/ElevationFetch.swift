import Foundation

struct ElevationFetch: BuildStep {
    static let lanes = max(2, min(6, Machine.workers))

    let context: BuildContext
    let relief: Relief
    let progress: ElevationProgress
    let lists: DEMTileLists

    /// The cells a source could not give are left to the others. Where none has them, a source cut
    /// short fails the build, and the next one goes on from there. A tile that the source refuses,
    /// or that came and does not read, is a hole with a warning. So is land that no source
    /// publishes.
    func run() async throws {
        let sources = relief.store.sources.steps
        let work = await FetchWeights(relief: relief, lists: lists).of(sources)
        let course = ProgressCourse(weights: work.map { Double($0.downloads) })
        progress.planned(conversions: work.map(\.conversions))
        var misses: [UnreachedCells] = []
        for (index, source) in sources.enumerated() {
            let step = FetchStep(
                index: index,
                endsDownloads: misses.allSatisfy { $0.trouble == nil } && FetchWork.endsDownloads(at: index, of: work),
                report: board.report(.elevation).part(index, of: course)
            )
            misses += try await fetch(from: source, step)
        }
        relief.store.forget()
        let lost = try await lost(of: misses)
        for (miss, cells) in zip(misses, lost) where !cells.isEmpty {
            guard case .cutShort(let trouble) = miss.reason else { continue }
            log.warn(
                "\(miss.source): \(ErrorWords.of(trouble)) — \(cells.count) tile(s) missing, not obtained from any source"
            )
            throw trouble
        }
        guard relief.ground.cells.isEmpty || relief.store.count() > 0 else {
            for (miss, cells) in zip(misses, lost) { warn(of: miss, lost: cells) }
            throw misses.lazy.compactMap(\.trouble).first ?? BuildError.noElevationTiles
        }
        progress.fetchFinished()
        for (miss, cells) in zip(misses, lost) { warn(of: miss, lost: cells) }
        warnOfUnpublished(misses, lost: lost)
        relief.unsure.withLock { $0.subtract(lost.joined()) }
    }

    private func fetch(from source: ElevationFetchSource, _ step: FetchStep) async throws -> [UnreachedCells] {
        switch source {
        case .tiled(let source): try await fetch(source, step)
        case .gedtm(let source):
            try await GEDTMFetch(context: context, relief: relief, progress: progress, source: source).run(step)
        case .viewfinder(let first, let others):
            try await ViewfinderFetch(
                context: context,
                relief: relief,
                progress: progress,
                first: first,
                others: others
            )
            .run(step)
        }
    }

    private func fetch(_ source: some DEMTileSource, _ step: FetchStep) async throws -> [UnreachedCells] {
        try await TiledDEMFetch(context: context, relief: relief, progress: progress, lists: lists, source: source)
            .run(step)
    }

    /// Of each, the cells that no source gave and that are not known to be sea. Without the
    /// coastline data mkgmap reports the unpublished ones.
    private func lost(of misses: [UnreachedCells]) async throws -> [[DegreeCell]] {
        let store = relief.store
        var lost = misses.map { $0.cells.filter { store.folder(of: $0) == nil && !store.sources.isSea($0) } }
        let coast = CoastData(
            runner: control.makeRunner(),
            folder: workDirectory.appendingPathComponent("coast", isDirectory: true),
            log: { log.append($0) }
        )
        let sea = try await coast.openSea(among: Set(lost.joined()))
        for index in lost.indices {
            if let sea {
                lost[index].removeAll(where: sea.contains)
            } else if misses[index].trouble == nil {
                relief.unsure.withLock { $0.formUnion(lost[index]) }
                lost[index] = []
            }
        }
        return lost
    }

    private func warn(of miss: UnreachedCells, lost: [DegreeCell]) {
        guard let trouble = miss.trouble else { return }
        if miss.isCutShort {
            let taken = miss.cells.count { relief.store.folder(of: $0) != nil }
            log.warn(
                "\(miss.source): \(ErrorWords.of(trouble))"
                    + (taken > 0 ? " — \(taken) cell(s) taken from the other sources" : "")
            )
        }
        guard !lost.isEmpty else { return }
        log.warn(
            "\(miss.source): \(lost.count) tile(s) not downloaded (\(lost.map(\.name).joined(separator: ", ")))"
                + " — no relief there in this build"
        )
    }

    /// Once for each cell, whatever sources lack it.
    private func warnOfUnpublished(_ misses: [UnreachedCells], lost: [[DegreeCell]]) {
        var told = Set<DegreeCell>(), unpublished: [DegreeCell] = []
        for (miss, cells) in zip(misses, lost) where miss.trouble != nil { told.formUnion(cells) }
        for (miss, cells) in zip(misses, lost) where miss.trouble == nil {
            unpublished += cells.filter { told.insert($0).inserted }
        }
        guard !unpublished.isEmpty else { return }
        log.warn(UnreachedCells.unpublished(unpublished.map(\.name)))
    }
}
