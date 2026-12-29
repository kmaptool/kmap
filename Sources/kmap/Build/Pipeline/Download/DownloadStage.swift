import Foundation

/// 1 bar for all regions: its fraction is not cleared in between.
struct DownloadStage: BuildStep {
    let context: BuildContext

    /// The extracts are held for the build, see `ExtractPins`.
    func run() async throws -> [URL] {
        let regions = recipe.regions
        let cached = regions.map { CachedExtract(url: Paths.cachedExtract(forRegion: $0.id)) }
        let answers = try await probes()
        // The cached copy stands in where the server did not answer.
        let sizes = regions.indices.map { answers[$0].source?.info.size ?? cached[$0].size }
        let served = Set(
            regions.indices.filter {
                let remote = answers[$0].source?.info
                return cached[$0].isCurrent(remote) || cached[$0].newer(than: remote) != nil
            }
        )
        let slices = DownloadSlices(sizes: sizes, served: served)
        let toFetch = regions.indices.map { served.contains($0) ? 0 : sizes[$0] }

        var outcomes: [ExtractOutcome] = []
        for (index, region) in regions.enumerated() {
            // A cached region needs no network and would run past a stop.
            try control.stopIfCancelled()
            guard let source = region.pbfURL else { throw BuildError.notDownloadable(region.name) }
            if regions.count > 1 { log.step("region \(index + 1) of \(regions.count): \(region.name)") }
            let job = ExtractJob(
                region: region,
                source: source,
                destination: cached[index].url,
                label: regions.count > 1 ? "\(index + 1)/\(regions.count)" + DownloadLine.separator : "",
                part: { slices.fraction(region: index, at: $0) },
                bytesAfter: toFetch[(index + 1)...].reduce(0) { $0 + Double($1) }
            )
            var outcome = try await fetch(job, answer: answers[index])
            while !ExtractPins(workDirectory: workDirectory).pin(job.destination) {
                try control.stopIfCancelled()
                outcome = try await fetch(job, answer: answers[index])
            }
            outcomes.append(outcome)
        }
        let extracts = cached.map(\.url)
        board.set(
            .download,
            outcomes.contains(where: \.worked) ? .done : .skipped,
            summary(of: extracts, fetched: outcomes.filter(\.fetched).count)
                + (outcomes.contains(where: \.unreached) ? " · " + t("server not reached") : "")
        )
        return extracts
    }

    private func fetch(_ job: ExtractJob, answer: ExtractProbe) async throws -> ExtractOutcome {
        let progress = ExtractProgress(context: context)
        var job = job
        // The answer names the file, which need not be the `-latest` one.
        if answer.source == nil, answer.refused == nil {
            board.set(.download, .running, t("checking for a newer extract"))
            job.adopt(await ExtractProbe.ask(job.source, server: control.servers), server: control.servers, log: log)
        } else {
            job.adopt(answer, server: control.servers, log: log)
        }
        if try await ExtractReuse(context: context, progress: progress).isServed(&job) {
            return ExtractOutcome(worked: job.verified, unreached: job.remote == nil)
        }
        try Task.checkCancellation()
        do {
            return ExtractOutcome(
                fetched: try await ExtractFetch(context: context, progress: progress).run(&job),
                worked: true
            )
        } catch {
            try control.rethrowIfFinal(error)
            // The mirror may answer the probe and fail the download.
            guard let fallback = job.fallback, job.cached.exists, job.cached.identity == fallback else { throw error }
            log.warn(
                "the download did not get through (\(ErrorWords.of(error)))"
                    + " — building from the cached extract (\(Fmt.bytes(job.cached.size))), which is out of date"
            )
            progress.settleOnCache(job)
            return ExtractOutcome(worked: true)
        }
    }

    private func summary(of extracts: [URL], fetched: Int) -> String {
        guard extracts.count > 1 else {
            return (fetched == 0 ? t("cached") : t("downloaded")) + " · "
                + Fmt.bytes(CachedExtract(url: extracts[0]).size)
        }
        let cached = extracts.count - fetched
        let how =
            fetched == 0
            ? t("all from the cache")
            : cached == 0
                ? t("all downloaded")
                : t("%1$d downloaded, %2$d from the cache", fetched, cached)
        return tn("%d extract(s)", extracts.count) + " — " + how
    }

    /// A build of 1 region probes later.
    private func probes() async throws -> [ExtractProbe] {
        guard recipe.regions.count > 1 else { return recipe.regions.map { _ in ExtractProbe() } }
        board.set(.download, .running, t("checking for a newer extract"))
        return try await ExtractProbe.ask(recipe.regions, server: control.servers)
    }
}
