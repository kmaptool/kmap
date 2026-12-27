import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Finds the extract of a region. The mirror has each under a dated name and under `-latest`, an
/// alias to the newest. When its server fails, the alias redirects to itself, answers 502 or hangs,
/// while the proxies still have the dated files. Then the files of the last days are requested by
/// name, and the newest found is the extract.
enum ExtractLocator {
    private static let latestSuffix = "-latest.osm.pbf"
    private static let datedSuffix = ".osm.pbf"

    /// How many days back a dated file is looked for.
    private static let daysBack = 6
    /// A healthy mirror answers in a fraction of a second. For the alias and for each dated name.
    private static let aliasTimeout: TimeInterval = 8, datedTimeout: TimeInterval = 6
    /// With a pause between them: 1 dropped answer does not mean that the mirror is down.
    private static let rounds = 3

    typealias Probe = @Sendable (URL, TimeInterval) async throws -> RemoteInfo

    private static func stem(of latest: URL) -> String? {
        let name = latest.lastPathComponent
        return name.hasSuffix(latestSuffix) ? String(name.dropLast(latestSuffix.count)) : nil
    }

    /// Whether `url` names one of the dated files `latest` stands for, on any host.
    static func isDated(_ url: URL, standingFor latest: URL) -> Bool {
        guard let stem = stem(of: latest) else { return false }
        let name = url.lastPathComponent
        guard name.hasPrefix(stem + "-"), name.hasSuffix(datedSuffix) else { return false }
        let date = name.dropFirst(stem.count + 1).dropLast(datedSuffix.count)
        return date.count == 6 && date.allSatisfy(\.isNumber)
    }

    /// The names of the last days, newest first. The mirror dates its files in UTC.
    static func datedFiles(for latest: URL, today: Date = Date()) -> [URL] {
        guard let stem = stem(of: latest) else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return (0...daysBack).compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { return nil }
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day else { return nil }
            let date = String(format: "%02d%02d%02d", year % 100, month, dayOfMonth)
            return latest.deletingLastPathComponent().appendingPathComponent("\(stem)-\(date)\(datedSuffix)")
        }
    }

    /// The dated names go in 2 waves, the likeliest first: 3 requests settle most failures.
    private static let firstWave = 3
    /// The pause before a throttled mirror is tried again, as `pause` counts.
    private static let throttledPause = 3

    private static let notFound = 404, tooManyRequests = 429

    private static func status(of error: Error) -> Int? {
        if case DownloadError.badStatus(let code) = error { return code }
        return nil
    }

    /// Probes `latest`, then the dated files of the last days. Throws the last error of the alias
    /// where nothing answers. A 404 for all the names is final: the region is gone. A 429 ends the
    /// round.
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
                // The file and its checksum are requested by the dated name, as proxies keep the
                // alias and its checksum apart.
                let named = isDated(info.finalURL, standingFor: latest) ? info.finalURL : latest
                return ExtractSource(url: named, md5: checksum(of: named), info: info, standIn: nil)
            } catch {
                if Task.isCancelled { throw error }
                var throttled = status(of: error) == tooManyRequests
                var gone = status(of: error) == notFound
                if !throttled {
                    let dated = datedFiles(for: latest, today: today)
                    for wave in [dated.prefix(firstWave), dated.dropFirst(firstWave)] where !wave.isEmpty {
                        let asked = await newestAnswering(Array(wave), probe: probe)
                        if let found = asked.found { return found }
                        gone = gone && asked.allGone
                        if asked.throttled { throttled = true; break }
                    }
                }
                round += 1
                guard round < rounds, !gone else { throw error }
                try await pause(throttled ? throttledPause : round)
            }
        }
    }

    private struct Asked {
        var found: ExtractSource?
        /// Every name answered 404: none of them exists.
        var allGone = true
        /// The mirror reports too many requests.
        var throttled = false
    }

    /// All candidates at once, and the newest that answers. They are newest first. Each answer has
    /// its own place and is not returned through the group: on x86-64 Windows, Swift 6.3 corrupts
    /// an index that a task returns.
    private static func newestAnswering(_ candidates: [URL], probe: @escaping Probe) async -> Asked {
        let answers = Locked([Result<RemoteInfo, Error>?](repeating: nil, count: candidates.count))
        await withTaskGroup(of: Void.self) { group in
            for (index, url) in candidates.enumerated() {
                group.addTask {
                    let answer: Result<RemoteInfo, Error>
                    do { answer = .success(try await probe(url, datedTimeout)) } catch { answer = .failure(error) }
                    answers.withLock { $0[index] = answer }
                }
            }
        }
        return pickNewest(candidates, answers.withLock { $0 })
    }

    /// The first candidate that answered, and the errors of the rest.
    private static func pickNewest(
        _ candidates: [URL],
        _ answers: [Result<RemoteInfo, Error>?]
    ) -> Asked {
        var asked = Asked()
        for (url, answer) in zip(candidates, answers) {
            switch answer {
            case .success(let info):
                if asked.found == nil {
                    asked.found = ExtractSource(
                        url: url,
                        md5: checksum(of: url),
                        info: info,
                        standIn: url.lastPathComponent
                    )
                }
            case .failure(let error):
                if status(of: error) != notFound { asked.allGone = false }
                if status(of: error) == tooManyRequests { asked.throttled = true }
            case nil:
                asked.allGone = false
            }
        }
        return asked
    }

    /// The address of the sum beside a file. A query stays behind it.
    static func checksum(of file: URL) -> URL? {
        var parts = URLComponents(url: file, resolvingAgainstBaseURL: true)
        parts?.percentEncodedPath += ".md5"
        return parts?.url
    }
}
