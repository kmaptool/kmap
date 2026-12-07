import Foundation

/// None of these fails a build.
struct DataPackStage: BuildStep {
    let context: BuildContext
    let packs: [DataPack]

    private var skipReason: String {
        if !packs.contains(where: \.isInstalled) { return t("nothing this build reads") }
        return settings.settings.toolchainUpdates == .never ? t("updates are off") : t("up to date")
    }

    func run(_ updates: [DataPackUpdate]) async throws {
        try control.stopIfCancelled()
        let missing = packs.filter { !$0.isInstalled }
        guard !updates.isEmpty || !missing.isEmpty else {
            board.set(.dataUpdate, .skipped, skipReason)
            return
        }
        // Or it draws as pending: a bar and a detail under a dot, no spinner.
        board.set(.dataUpdate, .running, t("starting"))
        var done: [String] = [], without: [String] = [], kept = false
        // Whatever the update setting: this is a first fetch.
        for pack in missing {
            if let failure = try await failure(of: pack, nil) {
                without.append("\(pack.what): " + t("not downloaded"))
                log.warn("could not download \(pack.what) - \(failure). Building without it: \(pack.withoutIt)")
            } else {
                done.append("\(pack.what) · \(Fmt.bytes(FileTools.size(of: pack.file)))")
            }
        }
        for update in updates {
            if let failure = try await failure(of: update.pack, update.news) {
                kept = true
                log.warn("could not update \(update.pack.what) — \(failure). Building with the pack already here")
            } else {
                done.append("\(update.pack.what) \(update.news.describedShortly)")
            }
        }
        if kept { done.append(done.isEmpty ? t("kept what was already here") : t("one kept")) }
        board.set(.dataUpdate, .done, (done + without).joined(separator: " · "))
    }

    /// A cancel is thrown; any other failure returns as part of a sentence.
    private func failure(of pack: DataPack, _ news: DataPack.News?) async throws -> String? {
        do {
            try control.stopIfCancelled()
            try await fetch(pack, news)
            return nil
        } catch {
            try control.rethrowIfCancelled(error)
            let words = ErrorWords.of(error)
            return words.hasSuffix(".") ? String(words.dropLast()) : words
        }
    }

    /// Nil `news` is a first fetch.
    private func fetch(_ pack: DataPack, _ news: DataPack.News?) async throws {
        if let news {
            log.step("updating \(pack.what) — \(Fmt.bytes(news.size))")
        } else {
            log.step("downloading \(pack.what), which this build asks for - kept for every build after")
        }
        board.beginPhase(.dataUpdate, t("starting"))
        let downloader = control.makeDownloader(log)

        let (what, board) = (pack.what, board)
        let monitor = Task {
            while !Task.isCancelled {
                let p = downloader.progress
                board.detail(
                    .dataUpdate,
                    "\(what) · " + p.line(secondsLeft: p.eta),
                    fraction: p.fraction
                )
                try? await Task.sleep(nanoseconds: StageBoard.progressTick)
            }
        }
        defer { monitor.cancel() }

        try await pack.fetch(
            using: downloader,
            connections: recipe.downloadConnections,
            lastModified: news?.lastModified
        )
        log.ok("\(pack.what) \(news == nil ? "installed" : "updated") — \(Fmt.bytes(FileTools.size(of: pack.file)))")
    }
}
