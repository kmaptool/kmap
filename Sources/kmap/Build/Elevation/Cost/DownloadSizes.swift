import Foundation

/// Requests the sizes of files from servers.
struct DownloadSizes: Sendable {
    /// Of more files than this only a sample is requested.
    static let mostAsked = 48
    static let sampleSize = 16
    private static let lanes = 6

    var ask: @Sendable (URL) async throws -> Int64 = { try await RemoteProbe.info(of: $0).size }

    /// Nil where no size is known.
    func total(of files: [URL]) async -> DownloadSize? {
        guard !files.isEmpty else { return .zero }
        let asksAll = files.count <= Self.mostAsked
        let sizes = await sizes(of: asksAll ? files : Self.sample(files)) { _ in false }
        guard asksAll, sizes.count == files.count else { return Self.mean(sizes, times: files.count) }
        return Self.sum(sizes).map { DownloadSize(bytes: $0, isExact: true, asked: sizes.count) }
    }

    /// Of files of which some may not exist. An absent one has a size of 0.
    func guess(for files: [URL], isAbsent: @escaping @Sendable (Error) -> Bool) async -> DownloadSize? {
        Self.mean(await sizes(of: Self.sample(files), isAbsent: isAbsent), times: files.count)
    }

    /// Spread over the list.
    private static func sample(_ files: [URL]) -> [URL] {
        let count = min(files.count, sampleSize)
        return (0..<count).map { files[$0 * files.count / count] }
    }

    private static func mean(_ sizes: [Int64], times count: Int) -> DownloadSize? {
        guard !sizes.isEmpty, let sum = sum(sizes) else { return nil }
        let (bytes, isTooMuch) = (sum / Int64(sizes.count)).multipliedReportingOverflow(by: Int64(count))
        return isTooMuch ? nil : DownloadSize(bytes: bytes, isExact: false, asked: sizes.count)
    }

    /// Nil past Int64: a server may report any number.
    private static func sum(_ sizes: [Int64]) -> Int64? {
        sizes.reduce(0) { sum, size in
            sum.flatMap { sum in
                let (next, isTooMuch) = sum.addingReportingOverflow(size)
                return isTooMuch ? nil : next
            }
        }
    }

    /// Without the unknown sizes, in no order.
    private func sizes(of files: [URL], isAbsent: @escaping @Sendable (Error) -> Bool) async -> [Int64] {
        let sizes = Locked<[Int64]>([])
        try? await TaskLanes.run(files.count, atOnce: Self.lanes) { index in
            do {
                let size = try await ask(files[index])
                sizes.withLock { $0.append(size) }
            } catch {
                if isAbsent(error) { sizes.withLock { $0.append(0) } }
            }
        }
        return sizes.withLock { $0 }
    }
}
