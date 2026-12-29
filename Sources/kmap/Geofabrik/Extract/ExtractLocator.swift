import Foundation

/// Finds the extract of a region on a mirror. When its server fails, the alias `-latest` redirects
/// to itself, returns 502 or hangs, while the proxies still have the dated files. Then the files of
/// the last days are requested by name, and the newest found is used.
enum ExtractLocator {
    typealias Probe = @Sendable (URL, TimeInterval) async throws -> RemoteInfo

    /// A healthy mirror answers in a fraction of a second.
    private static let aliasTimeout: TimeInterval = 8, datedTimeout: TimeInterval = 6
    /// With a pause between them, as 1 dropped request does not mean that the mirror is down.
    private static let rounds = 3
    /// The dated names go in 2 waves, the likeliest first: 3 requests are usually enough.
    private static let firstWave = 3
    /// The pause before a throttled mirror is tried again, as `pause` counts.
    private static let throttledPause = 3

    private static let notFound = 404, tooManyRequests = 429

    /// Probes `latest`, then the dated files of the last days. Throws the last error of the alias
    /// where nothing answers. A 404 for all the names is final, and a 429 ends the round.
    static func locate(
        _ latest: URL,
        today: Date = Date(),
        probe: @escaping Probe = { try await RemoteProbe.info(of: $0, timeout: $1) },
        pause: (Int) async throws -> Void = Retry.backOff
    ) async throws -> ExtractSource {
        var round = 0
        while true {
            do {
                let info = try await probe(latest, aliasTimeout)
                // The file and its checksum are requested by the dated name, as proxies cache the
                // alias and its checksum apart.
                let isNamed = ExtractNames.isDated(info.finalURL, of: latest)
                return ExtractSource(url: isNamed ? info.finalURL : latest, info: info)
            } catch {
                if Task.isCancelled { throw error }
                var throttled = isThrottled(error), gone = isGone(error)
                if !throttled {
                    let dated = ExtractNames.dated(for: latest, today: today)
                    for names in [dated.prefix(firstWave), dated.dropFirst(firstWave)] where !names.isEmpty {
                        let wave = await ExtractWave(Array(names), timeout: datedTimeout, probe: probe)
                        if let found = wave.found { return found }
                        gone = gone && wave.allGone
                        throttled = wave.isThrottled
                        if throttled { break }
                    }
                }
                round += 1
                guard round < rounds, !gone else { throw error }
                try await pause(throttled ? throttledPause : round)
            }
        }
    }

    /// Records the answers to every name, as the alias alone may hang, and of the host that a
    /// redirect leads to.
    static func locate(_ latest: URL, noting server: ServerRecord) async throws -> ExtractSource {
        let found = try await locate(latest) { url, timeout in
            try await server.noting(url) { try await RemoteProbe.info(of: url, timeout: timeout) }
        }
        server.answerCame(from: found.url)
        return found
    }

    static func isGone(_ error: Error) -> Bool { status(of: error) == notFound }

    static func isThrottled(_ error: Error) -> Bool { status(of: error) == tooManyRequests }

    private static func status(of error: Error) -> Int? {
        if case DownloadError.badStatus(let code, _) = error { return code }
        return nil
    }
}
