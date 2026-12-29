import Foundation

/// The answers for several names of an extract, requested at once.
struct ExtractWave {
    private(set) var found: ExtractSource?
    /// Every name answered 404: none of them exists.
    private(set) var allGone = true
    /// The mirror reports too many requests.
    private(set) var isThrottled = false

    /// - Parameter names: the newest first. The first that answers is the one found.
    init(_ names: [URL], timeout: TimeInterval, probe: @escaping ExtractLocator.Probe) async {
        for (url, answer) in zip(names, await Self.answers(for: names, timeout: timeout, probe: probe)) {
            switch answer {
            case .success(let info):
                if found == nil { found = ExtractSource(url: url, info: info, standIn: url.lastPathComponent) }
            case .failure(let error):
                if !ExtractLocator.isGone(error) { allGone = false }
                if ExtractLocator.isThrottled(error) { isThrottled = true }
            case nil:
                allGone = false
            }
        }
    }

    /// Each answer has its own slot and is not returned through the group: on x86-64 Windows, Swift
    /// 6.3 corrupts an index that a task returns.
    private static func answers(
        for names: [URL],
        timeout: TimeInterval,
        probe: @escaping ExtractLocator.Probe
    ) async -> [Result<RemoteInfo, Error>?] {
        let answers = Locked([Result<RemoteInfo, Error>?](repeating: nil, count: names.count))
        await withTaskGroup(of: Void.self) { group in
            for (index, url) in names.enumerated() {
                group.addTask {
                    let answer: Result<RemoteInfo, Error>
                    do { answer = .success(try await probe(url, timeout)) } catch { answer = .failure(error) }
                    answers.withLock { $0[index] = answer }
                }
            }
        }
        return answers.withLock { $0 }
    }
}
