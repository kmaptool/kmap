import Foundation

/// The sizes of the extracts, requested once per region.
@MainActor
final class ExtractSizes {
    /// After a failure. Otherwise every frame would send a request.
    private static let retryAfter: TimeInterval = 60

    private var bytes: [String: Int64] = [:]
    private var probing: Set<String> = []
    private var failed: [String: Date] = [:]

    subscript(id: String) -> Int64? { bytes[id] }
    subscript(region: Region) -> Int64? { bytes[region.id] }

    func isProbing(_ region: Region) -> Bool { probing.contains(region.id) }

    func probe(_ region: Region) {
        guard let url = region.pbfURL, bytes[region.id] == nil, !probing.contains(region.id),
            failed[region.id].map({ Date().timeIntervalSince($0) > Self.retryAfter }) ?? true
        else { return }
        probing.insert(region.id)
        Task { [weak self] in
            let info = try? await RemoteProbe.info(of: url)
            self?.end(region.id, size: info?.size)
        }
    }

    private func end(_ id: String, size: Int64?) {
        probing.remove(id)
        if let size { bytes[id] = size } else { failed[id] = Date() }
    }
}
