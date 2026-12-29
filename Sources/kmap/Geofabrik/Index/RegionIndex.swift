import Foundation

/// The index of the regions of Geofabrik.
final class RegionIndex: Sendable {
    typealias Request = (URL, TimeInterval) async throws -> Data

    private static let url = URL(string: "https://download.geofabrik.de/index-v1.json")!
    private static let timeout: TimeInterval = 60

    /// Loaded in a task and read by the interface.
    private let tree: Locked<RegionTree>

    init(_ tree: RegionTree = RegionTree()) { self.tree = Locked(tree) }

    var regions: [String: Region] { tree.withLock { $0.regions } }
    var rootIDs: [String] { tree.withLock { $0.rootIDs } }

    /// The copy on the disk, of any age, without a request. Nil where there is none, or a damaged one.
    static func kept() -> RegionIndex? { RegionIndexCache.tree().map(RegionIndex.init) }

    /// From the disk where the copy is fresh, else from the server. Where the server fails, or
    /// returns no index, as the page of a proxy, the copy is used whatever its age.
    /// - Returns: whether the index is from the server.
    @discardableResult
    func load(
        forceRefresh: Bool = false,
        asking ask: Request = { try await Fetch.data($0, timeout: $1) }
    ) async throws -> Bool {
        Paths.bootstrap()
        if !forceRefresh, let kept = RegionIndexCache.freshContent(), (try? parse(kept)) != nil { return false }
        let answer: Data
        do {
            answer = try await ask(Self.url, Self.timeout)
        } catch {
            if error.isStop || Task.isCancelled { throw CancellationError() }
            try useKept(for: .network(error.localizedDescription))
            return false
        }
        do {
            try parse(answer)
        } catch {
            try useKept(for: error as? RegionIndexError ?? .malformed(error.localizedDescription))
            return false
        }
        // The copy is replaced only by an index that reads.
        RegionIndexCache.keep(answer)
        return true
    }

    func parse(_ data: Data) throws {
        let read = try RegionIndexReader.tree(from: data)
        tree.withLock { $0 = read }
    }

    func region(_ id: String) -> Region? { regions[id] }

    /// True for the region itself too.
    func isAncestor(_ ancestor: String, of id: String) -> Bool { tree.withLock { $0 }.isAncestor(ancestor, of: id) }

    /// The region and those it is in, the nearest first.
    func line(of id: String) -> [Region] { tree.withLock { $0 }.line(of: id) }

    /// Region id to country id.
    func countries(of regions: [Region]) -> [String: String] {
        let tree = tree.withLock { $0 }
        return Dictionary(regions.map { ($0.id, tree.country(of: $0.id)) }) { $1 }
    }

    /// Those at the root for nil.
    func children(of id: String?) -> [Region] { tree.withLock { $0 }.children(of: id) }

    /// From the root down to the region, with arrows.
    func breadcrumb(_ id: String?) -> String {
        let names = id.map { line(of: $0).map(\.name) } ?? []
        return (["World"] + names.reversed()).joined(separator: " \(Glyph.arrowRight) ")
    }

    /// The best matches first.
    func search(_ query: String, limit: Int = 300) -> [Region] {
        RegionSearch.find(query, in: regions.values, limit: limit)
    }

    /// The copy of any age. Throws the error where there is none.
    private func useKept(for error: RegionIndexError) throws {
        guard let kept = RegionIndexCache.tree() else { throw error }
        tree.withLock { $0 = kept }
    }
}
